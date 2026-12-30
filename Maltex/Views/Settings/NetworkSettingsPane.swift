import SwiftUI

struct NetworkSettingsPane: View {
    @EnvironmentObject var settings: SettingsStore

    var body: some View {
        Form {
            Section("代理服务") {
                Toggle("启用代理", isOn: $settings.proxyEnabled)

                if settings.proxyEnabled {
                    LabeledContent("代理服务器地址") {
                        TextField("127.0.0.1", text: $settings.proxyHost)
                            .labelsHidden()
                            .textFieldStyle(.roundedBorder)
                            .multilineTextAlignment(.leading)
                            .frame(width: 220)
                    }

                    LabeledContent("端口") {
                        TextField("1080", text: $settings.proxyPort)
                            .labelsHidden()
                            .textFieldStyle(.roundedBorder)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 100)
                    }

                    LabeledContent("用户名") {
                        TextField("可选", text: $settings.proxyUser)
                            .labelsHidden()
                            .textFieldStyle(.roundedBorder)
                            .multilineTextAlignment(.leading)
                            .frame(width: 220)
                    }

                    LabeledContent("密码") {
                        SecureField("可选", text: $settings.proxyPass)
                            .labelsHidden()
                            .textFieldStyle(.roundedBorder)
                            .multilineTextAlignment(.leading)
                            .frame(width: 220)
                    }
                }
            }

            Section("HTTP/FTP/SFTP") {
                SettingsNumberRow("最大重试次数", value: $settings.maxTries, unit: "次")
                SettingsNumberRow("重试等待", value: $settings.retryWait, unit: "秒")
                SettingsNumberRow("连接超时", value: $settings.connectTimeout, unit: "秒")
                SettingsNumberRow("传输超时", value: $settings.timeout, unit: "秒")

                Toggle("校验证书", isOn: $settings.checkCertificate)

                LabeledContent("用户代理") {
                    TextField("默认", text: $settings.userAgent)
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: 280)
                }

                LabeledContent("引用页") {
                    TextField("默认", text: $settings.referer)
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: 280)
                }
            }
        }
        .formStyle(.grouped)
        .maltexSoftScrollEdgeEffect(for: [.top, .bottom])
    }
}
