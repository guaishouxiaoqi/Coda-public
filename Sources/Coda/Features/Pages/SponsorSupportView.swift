import SwiftUI

/// Project support and feedback links for the independent public fork.
struct SponsorSupportView: View {
    private let info = AppAboutInfo()

    var body: some View {
        SettingsPageForm {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("支持 Coda-public")
                        .font(.headline)
                    Text("此独立分支目前没有配置赞助或定制服务渠道。欢迎通过 GitHub Star 支持项目，或提交问题与功能建议。")
                        .font(Theme.Typography.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 6)
            }

            Section {
                if let url = info.customRepositoryURL {
                    Link(destination: url) {
                        Label("打开项目 GitHub 仓库", systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                }
                if let url = info.customIssuesURL {
                    Link(destination: url) {
                        Label("提交问题与功能建议", systemImage: "exclamationmark.bubble")
                    }
                }
                if let url = info.customReleasesURL {
                    Link(destination: url) {
                        Label("查看版本发布", systemImage: "shippingbox")
                    }
                }
            } header: {
                Text("参与项目")
            } footer: {
                Text("功能迁移来源和许可证信息见仓库 README 与 ThirdPartyNotices。")
                    .font(Theme.Typography.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .settingsPageTitle("项目支持与反馈")
    }
}
