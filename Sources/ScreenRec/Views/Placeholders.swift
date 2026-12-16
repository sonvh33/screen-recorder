import ScreenRecCore
import SwiftUI

struct MainFormView: View { let model: AppModel; var body: some View { Text("Sẵn sàng").padding(40) } }
struct RecordingView: View { let model: AppModel; var body: some View { Text("Đang ghi").padding(40) } }
struct ProcessingView: View { let model: AppModel; var body: some View { Text("Đang tạo file…").padding(40) } }
struct SavedView: View { let model: AppModel; var body: some View { Text("Đã lưu bản ghi").padding(40) } }
struct ToastView: View { let text: String?; var body: some View { EmptyView() } }
