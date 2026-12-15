import SwiftUI

struct SetupView: View {
    @ObservedObject var settings: AppSettings
    var isFirstRun: Bool = false
    var onSaved: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var errorMessage: String?
    @State private var isSaving = false

    var body: some View {
        Form {
            Section {
                Picker("索引取盘", selection: $settings.activeSource) {
                    Text("小蓝 WebDAV").tag(BookSource.webdav.rawValue)
                    Text("缤纷云 S3").tag(BookSource.s3.rawValue)
                }
                .pickerStyle(.segmented)
            } footer: {
                Text("选择从哪个盘拉取书库索引；两套凭据都保留在本机，可随时切换。正文下载固定走小蓝主盘，缤纷云目前只备份索引。")
            }

            if settings.source == .webdav {
                webdavSection
            } else {
                s3Section
            }

            Section {
                Button {
                    save()
                } label: {
                    HStack {
                        Spacer()
                        if isSaving {
                            ProgressView()
                        } else {
                            Text("保存")
                                .fontWeight(.semibold)
                        }
                        Spacer()
                    }
                }
                .disabled(isSaving)
            } footer: {
                Text("保存后点右上角刷新加载书库；账号密钥只保存在本机 Keychain，不会上传到其他服务器。")
            }
        }
        .navigationTitle(isFirstRun ? "连接书库" : "设置")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !isFirstRun {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        dismiss()
                    }
                }
            }
        }
        .alert("无法保存", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("好", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var webdavSection: some View {
        Section {
            TextField("WebDAV 地址", text: $settings.baseURL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
                .textContentType(.URL)

            TextField("用户名", text: $settings.username)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textContentType(.username)

            SecureField("密码", text: $settings.password)
                .textContentType(.password)

            TextField("索引路径", text: $settings.indexPath)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        } header: {
            Text("Cloudreve WebDAV（主盘）")
        } footer: {
            Text("地址填到 /dav 为止，例如 https://pan.lansod.cn/dav。索引路径默认是 小说书库/书库索引.html。")
        }
    }

    private var s3Section: some View {
        Section {
            TextField("端点 Endpoint", text: $settings.s3Endpoint)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
                .textContentType(.URL)

            TextField("Access Key", text: $settings.s3AccessKey)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

            SecureField("Secret Key", text: $settings.s3SecretKey)
                .textContentType(.password)

            TextField("存储桶 Bucket", text: $settings.s3Bucket)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

            TextField("区域 Region", text: $settings.s3Region)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

            TextField("索引路径", text: $settings.s3IndexPath)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        } header: {
            Text("缤纷云 S3（备份盘）")
        } footer: {
            Text("端点默认 https://s3.bitiful.net，区域 cn-east-1，桶 ncm-archive。索引路径默认是 小说书库/书库索引.html。")
        }
    }

    private func save() {
        isSaving = true
        defer { isSaving = false }

        do {
            try settings.save()
            onSaved?()
            if !isFirstRun {
                dismiss()
            }
        } catch {
            errorMessage = (error as? AppError)?.message ?? error.localizedDescription
        }
    }
}
