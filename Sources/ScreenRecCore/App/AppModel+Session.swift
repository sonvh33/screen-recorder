import Foundation

extension AppModel {
    // MARK: Khi đang ghi (FR-09)

    public func togglePause() {
        guard let session else { return }
        switch phase {
        case .recording:
            session.pause()
            clock.pause(at: env.now())
            phase = .paused
        case .paused:
            session.resume()
            clock.resume(at: env.now())
            phase = .recording
        default:
            break
        }
    }

    /// BR-08: chỉ tắt/bật tiếng được khi lúc bắt đầu đã bật mic.
    public func toggleMicMute() {
        guard isRecording, sessionHasMic, !micLost, let session else { return }
        micMuted.toggle()
        session.setMicMuted(micMuted)
    }

    // MARK: Dừng và tạo file (FR-10)

    public func stopAndFinalize() async {
        guard isRecording, let session, let pending else { return }
        let duration = clock.elapsed(at: env.now())
        stopMonitors()
        self.session = nil
        self.pending = nil
        recordingTarget = nil
        phase = .finalizing
        finalize = FinalizeStatus(steps: [], index: 0, fraction: 0, duration: duration)
        // BR-12 (M6): dưới 1 giây thì bỏ luôn, không finish file trung gian rồi mới xóa.
        if duration < 1 {
            await session.discard()
            try? RecoveryStore(saveFolder: saveFolder).remove(pending)
            finalize = nil
            notice = Msg.tooShort
            phase = .ready
            startReadyTimer()
            refreshDisk()
            return
        }
        do {
            try await session.stop()
        } catch {
            finalize = nil
            notice = Msg.finalizeFailed
            phase = .ready
            startReadyTimer()
            return
        }
        await runFinalize(pending, duration: duration, lenient: false)
    }

    func runFinalize(_ p: PendingRecording, duration: Double, lenient: Bool) async {
        let plan = OutputPlan.make(baseName: p.info.baseName, folder: saveFolder, exportMp3: exportMp3, hasMic: p.info.hasMic)
        phase = .finalizing
        // I2b: không đủ chỗ cho các file sẽ tạo thì chưa chạy, giữ file trung gian để thử lại bằng khôi phục.
        let required = DiskMath.finalizeRequiredBytes(intermediateBytes: env.fileSize(p.movieURL) ?? 0, duration: duration,
                                                      mp3Count: plan.filter { $0.kind != .mp4 }.count)
        if let free = env.disk.realFreeBytes(at: saveFolder), free < required {
            finalize = nil
            notice = Msg.finalizeNoSpace
            phase = .ready
            startReadyTimer()
            refreshDisk()
            return
        }
        finalize = FinalizeStatus(steps: plan.map(\.kind), index: 0, fraction: 0, duration: duration)
        do {
            let files = try await env.finalizer.run(input: p.movieURL, plan: plan, lenient: lenient) { [weak self] index, fraction in
                Task { @MainActor in
                    guard self?.phase == .finalizing else { return }
                    self?.finalize?.update(step: index, fraction: fraction)
                }
            }
            try? RecoveryStore(saveFolder: saveFolder).remove(p)
            finalize = nil
            saved = SavedResult(files: files, duration: duration, folder: saveFolder)
            phase = .saved
        } catch {
            // BR-16: giữ thư mục tạm để thử lại bằng khôi phục.
            finalize = nil
            notice = Msg.finalizeFailed
            phase = .ready
            startReadyTimer()
        }
        refreshDisk()
    }

    public func newRecording() {
        guard phase == .saved || phase == .ready else { return }
        saved = nil
        notice = nil
        phase = .ready
        refreshDisk()
        startReadyTimer()
    }

    public func open(_ file: SavedFile) { env.openURL(file.url) }
    public func openSaveFolder() { env.openURL(saveFolder) }

    public func revealSaved() {
        if let mp4 = saved?.files.first(where: { $0.kind == .mp4 }) { env.reveal([mp4.url]) }
    }

    // MARK: Sự cố khi đang ghi (BR-13)

    func handleCaptureStop(_ reason: CaptureStopReason) async {
        guard isRecording else { return }
        let target = recordingTarget
        let sourceMessage = target?.isWindow == true ? Msg.windowClosed : Msg.displayGone
        let message: String
        switch reason {
        case .sourceGone:
            message = sourceMessage
        case .failed:
            // M2: writer hoặc stream hỏng. Ổ gần đầy thì nói rõ, nguồn đã mất thì giữ câu của nguồn, còn lại là câu chung.
            if let free = env.disk.realFreeBytes(at: saveFolder), DiskMath.needsConfirm(freeBytes: free) {
                message = Msg.diskFull
            } else if await sourceIsMissing(target) {
                message = sourceMessage
            } else {
                message = Msg.recordingInterrupted
            }
        }
        guard isRecording else { return }
        showToast(message)
        await stopAndFinalize()
    }

    private func sourceIsMissing(_ target: CaptureTarget?) async -> Bool {
        switch target {
        case let .window(id)?: return !(await env.sources.windowExists(id))
        case let .display(id)?:
            guard let list = try? await env.sources.displays() else { return false }
            return !list.contains { $0.id == id }
        case nil: return false
        }
    }

    public func checkIncidents() async {
        await checkDisk()
        await checkWindow()
    }

    func checkDisk() async {
        guard isRecording else { return }
        let intermediate = pending.flatMap { env.fileSize($0.movieURL) } ?? 0
        if let free = env.disk.realFreeBytes(at: saveFolder), DiskMath.mustStop(freeBytes: free, intermediateBytes: intermediate) {
            showToast(Msg.diskFull)
            await stopAndFinalize()
        }
    }

    func checkWindow() async {
        guard isRecording, case let .window(id)? = recordingTarget else { return }
        if await env.sources.windowExists(id) {
            windowMissCount = 0
            return
        }
        // Một lần liệt kê hụt (ví dụ lúc chuyển Space) chưa đủ để kết luận cửa sổ đã đóng.
        windowMissCount += 1
        if windowMissCount >= 2 {
            showToast(Msg.windowClosed)
            await stopAndFinalize()
        }
    }

    /// Gọi khi cắm/rút màn hình. Màn hình đang ghi biến mất thì dừng và lưu.
    /// Chỉ kết luận đã mất sau hai lần liệt kê thành công liên tiếp (cách nhau ~0,5 giây) đều không thấy màn hình (I5).
    public func screensChanged() async {
        let listed = await refreshSources()
        guard isRecording, case let .display(id)? = recordingTarget else { return }
        guard listed, !displays.contains(where: { $0.id == id }) else { return }
        try? await Task.sleep(for: displayRecheckDelay)
        guard isRecording, recordingTarget == .display(id), let again = try? await env.sources.displays() else { return }
        displays = again
        guard !again.contains(where: { $0.id == id }), isRecording, recordingTarget == .display(id) else { return }
        showToast(Msg.displayGone)
        await stopAndFinalize()
    }

    /// Gọi khi cắm/rút micro. Micro đang ghi biến mất thì ghi tiếp với tiếng mic im lặng.
    public func micsChanged() {
        refreshMics()
        guard isRecording, sessionHasMic, !micLost, let id = recordingMicID, !mics.contains(where: { $0.id == id }) else { return }
        micLost = true
        micMuted = true
        session?.setMicMuted(true)
        showToast(Msg.micLost)
    }

    func startMonitors() {
        monitorTask?.cancel()
        monitorTask = Task { [weak self] in
            var tick = 0
            while !Task.isCancelled {
                let interval = self?.monitorInterval ?? .seconds(2)
                try? await Task.sleep(for: interval)
                tick += 1
                guard !Task.isCancelled, let self, self.isRecording else { return }
                // Chạy trong Task riêng: stopAndFinalize hủy monitorTask, không được kéo theo việc dừng và tạo file.
                let diskTick = tick % self.diskCheckEvery == 0
                await Task { @MainActor in
                    if diskTick { await self.checkDisk() }
                    await self.checkWindow()
                }.value
            }
        }
    }

    func stopMonitors() {
        monitorTask?.cancel()
        monitorTask = nil
    }

    /// Badge 34: hiện 6 giây rồi tự ẩn.
    func showToast(_ text: String) {
        toast = text
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled, let self, self.toast == text else { return }
            self.toast = nil
        }
    }

    // MARK: Khôi phục (BR-14) và thoát (BR-15)

    public func checkRecovery() async {
        guard phase == .ready else { return }
        let store = RecoveryStore(saveFolder: saveFolder)
        guard let p = store.scanUnfinished().first else { return }
        let duration = await env.probeDuration(p.movieURL) ?? 0
        guard phase == .ready else { return }
        let kind = DialogKind.recovery(date: Format.recoveryDate(p.info.startedAt), duration: Format.hms(duration))
        let first = await env.dialogs.ask(kind)
        guard phase == .ready else { return }
        Finalizer.removeStalePartials(baseName: p.info.baseName, folder: saveFolder)
        if first == .primary {
            await runFinalize(p, duration: duration, lenient: true)
        } else {
            let confirm = await env.dialogs.ask(.confirmDeleteRecovery)
            guard phase == .ready else { return }
            if confirm == .secondary { try? store.remove(p) }
        }
    }

    /// Trả true nếu được phép thoát. Đang ghi thì hỏi lại; chọn Dừng và thoát thì lưu xong mới trả true.
    public func confirmQuit() async -> Bool {
        switch phase {
        case .recording, .paused:
            guard await env.dialogs.ask(.quitWhileRecording) == .secondary else { return false }
            await stopAndFinalize()
            // Phiên có thể đã kết thúc lúc hộp thoại mở: đợi tạo file xong mới cho thoát.
            while phase == .finalizing { try? await Task.sleep(for: .milliseconds(20)) }
            return true
        case .finalizing:
            return false
        default:
            return true
        }
    }
}
