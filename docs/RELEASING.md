# GitHub → App Store Connect

## 流程

- main 推送 / PR：翻译校验 → 包级 100% 覆盖率门禁 → 原生编译与 iPhone/Duo UI 测试。
- 推送 `v1.0.0` 标签：复用全部 CI；通过后签名 Archive，上传 TestFlight。
- Actions → App Store delivery → Run workflow：选择 `submit`，填写已经处理完成的 version/build，将该构建提交 Apple 审核。审核通过后仍需手动发布。
- Apple 审核不能由 CI 绕过；上传、提交审核、审核后发布是三个不同步骤。

## 首次配置

1. 建立 GitHub 私有仓库，推送 main，启用 Actions。
2. 建立名为 `app-store` 的 GitHub Environment。建议对该环境配置 required reviewers；发布任务只能读取此环境的发布凭据。
3. Environment Variables：`APP_BUNDLE_ID`、`APPLE_TEAM_ID`、`APP_PROFILE_NAME`（仅支持英文字母、数字、空格、下划线、点、横线）。
4. Environment Secrets：
   - `ASC_KEY_ID` / `ASC_ISSUER_ID` / `ASC_KEY_P8_BASE64`：App Store Connect API Key，私钥内容经 base64 编码。需要有上传和提交审核权限。
   - `CERTIFICATE_BASE64` / `CERTIFICATE_PASSWORD`：Apple Distribution 证书及私钥导出的加密 p12，以及它的密码。
   - `PROFILE_BASE64`：匹配正式 Bundle ID 和 CloudKit 容器的 App Store provisioning profile。
   - `KEYCHAIN_PASSWORD`：随机的临时 CI keychain 密码。
5. 将 entitlements 与 Infrastructure.swift 内的 iCloud 容器换成自己团队拥有的容器，部署生产 CloudKit schema。
6. App Store Connect 预先建立 App，完成隐私政策、截图、年龄分级、隐私标签、审核说明、加密合规及版本资料。submit 不覆盖这些资料，缺项会失败。
7. Runner 必须提供支持本项目的 Swift 工具链、iOS 模拟器运行时和 iPhone Duo 机型。macos-latest 不保证具有 Xcode 27 / Duo；若不具备，需选择已包含它们的 GitHub runner 镜像或专用 macOS runner，不能跳过 Duo 检查冒充通过。工作流通过仓库变量 `APPLE_RUNNER` 指定 runner 标签。
8. 在本机或 CI 运行 bundle install 后，将生成的 Gemfile.lock 提交以锁定 fastlane 依赖。本次未下载或执行 fastlane，也未上传任何构建。

## 发布

```sh
git tag v1.0.0
git push origin v1.0.0
```

标签发布的 build number 为 `1000000 + GitHub run_number`；重复运行同一工作流仍使用同一 build，不会悄悄另发一个构建。若需新的构建，可手动触发 testflight 并指定更大的 build，或发下一个版本标签。所有历史上传构建号必须低于新构建号。

发布任务会验证 profile 的 team、bundle、名称与分发类型；仅使用临时 keychain，结束时清理证书、profile。不要将证书、私钥、密码或恢复密钥提交到 Git。IPA 构建保留 14 天，访问权限受仓库 Actions 权限控制。

## 当前状态

工作流文件已落地，尚未连接真实 GitHub 仓库或执行 GitHub Actions，尚未验证真实签名与 App Store 上传。正式启用前应先完成一次 TestFlight 上传演练，再启用提交审核。

## 月度订阅

本地调试使用 `StoreKit/Still.storekit`。Xcode 的 Still scheme 已关联该文件。TestFlight 和 App Store 使用 App Store Connect 商品。

1. 由账户持有人在“商务”签署付费 App 协议，并填写税务和收款信息。
2. 在 App 的“订阅”中创建 STILL 订阅群组，添加自动续期订阅。产品 ID 填 `design.still.authenticator.monthly`，周期选「1 个月」。添加中英文名称、说明和审核截图。
3. 选择中国大陆店面，核实并选择 ¥9.90 的月度价格点。若后台未提供该价格点，需要产品负责人确认售价后再发布。为计划销售的店面分别核实价格与可售状态。
4. 在推介优惠中选择「免费试用」和「1 周」，设置适用店面和起止时间。Apple 按订阅群组判断资格。购买页由 StoreKit 显示该 Apple 账户实际可用的优惠及本地化续订价格。
5. 在 TestFlight 用沙盒账号验证首次购买、已使用试用的账号、续费、取消后的剩余权益、恢复购买和到期后的备份入口。上传公开隐私政策链接，在版本页面关联首次订阅，再按原流程手动提交审核。

[Apple 付费协议](https://developer.apple.com/help/app-store-connect/manage-agreements/sign-and-update-agreements/) · [订阅定价](https://developer.apple.com/help/app-store-connect/manage-subscriptions/manage-pricing-for-auto-renewable-subscriptions/) · [试用优惠](https://developer.apple.com/help/app-store-connect/manage-subscriptions/set-up-introductory-offers-for-auto-renewable-subscriptions/) · [首次订阅审核](https://developer.apple.com/help/app-store-connect/manage-submissions-to-app-review/submit-an-in-app-purchase/)
