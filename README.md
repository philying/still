# STILL Authenticator

原生 SwiftUI iOS 验证器，最低 iOS 17。普通 iPhone 竖屏为验证码列表；可用宽度 ≥640pt 时显示列表与详情双栏；辅助功能大字体时回到单栏。布局不依赖机型名称，支持 Duo 内外屏与窄窗口切换。中文、英文、跟随系统均已接入原生 String Catalog。

## 打开与运行

打开 `Still.xcodeproj`，选择共享 Scheme `Still` 和目标 iPhone。真机运行需在 Signing & Capabilities 选择自己的开发团队，并将 bundle ID 与 iCloud container 改为该团队拥有的标识。源码内的默认容器是 `iCloud.design.still.authenticator`。

本地验证码、扫码和文件恢复不依赖业务服务器。CloudKit 需要有效的 Apple 开发者配置和 iCloud 登录，未配置时不得将同步状态理解为已备份。

## 月度订阅

首次打开即开始 7 天免费试用，可直接添加账号、使用验证码和同步；试用到期后才提示订阅，用户确认购买后才会按商店显示的条款续订。中国大陆目标售价为每月 ¥9.90，购买页显示当前店面返回的价格。有效订阅提供验证码、添加账号和 iCloud 同步。到期后仍可解锁保险库以导出加密备份或恢复账号。换机后可用原购买账户恢复订阅，验证码账号通过独立的迁移流程恢复。

本地调试可在 Xcode 运行 Still scheme，使用 StoreKit Transaction Manager 测试购买和到期。正式商品配置见 [发布说明](docs/RELEASING.md)。

## 已实现

- 标准 TOTP：SHA-1 / SHA-256 / SHA-512，6/8 位，自定义周期；RFC 6238 完整测试向量。
- 原生相机扫描 `otpauth://totp`；手动输入；参数校验；搜索；本机限时剪贴板。
- 设备所有者认证，支持系统选择 Face ID、Touch ID 或设备密码；后台遮挡并锁定、清除内存中的账号与备份。
- AES-256-GCM 本地保险库，设备专属 Keychain 密钥，原子文件写入和完整文件保护。
- 独立随机 256 位恢复密钥保护的 `.still` 加密文件，导出/导入、完整性验证、重复导入合并。
- CloudKit 私有数据库密文快照，独立同步 Keychain 密钥，乐观并发冲突检测；数据到达但密钥未到时不创建替代密钥。
- 最近删除保留 tombstone；合并依据 UUID 与修改时间，同一时刻冲突优先保留删除，避免误复活。
- 同步期间的本地编辑和锁屏/解锁不丢数据、不将旧会话解密结果重新暴露。

首次创建或修改账号后，在“设置”点击同步。本版本尚未启用后台自动同步；旧机面对面迁移通过加密文件与“文件”App 的隔空投送完成，未实现二维码配对直传。仅支持标准 TOTP，不支持厂商专有推送认证或 HOTP。

## TDD 与覆盖率

```sh
bash scripts/test.sh
python3 scripts/check_localization.py
```

测试遵循先失败、再实现、再回归：第一轮先定义 OTP/保险库规格，第二轮定义应用状态规格，第三轮对 Base32 填充、同时间删除冲突和同步中重新解锁建立失败回归后修复。

`scripts/test.sh` 使用 Apple Swift Testing 与 LLVM 覆盖率，要求 `Sources/` 下**每个业务与应用状态源文件的行、函数、region 覆盖率均达到 100%**。报告写入 `TestEvidence/package-coverage.json`；不会只看四舍五入后的百分比，也不会排除未执行的包内源码。

这不是整应用 100%：`Still/` 下 SwiftUI 页面与 Keychain / CloudKit / 相机等平台适配器必须通过独立的 iOS 测试验证；其完整覆盖率由 Xcode 单独输出，不计入上述包级 100%。完整应用覆盖率未达 100% 时，不应对外宣称整项目达标。

```sh
# 原生构建（无须运行时）
xcodebuild -project Still.xcodeproj -scheme Still \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath DerivedData CODE_SIGNING_ALLOWED=NO build-for-testing

# 需要已安装的模拟器运行时
bash scripts/test-ios.sh 'iPhone 18 Pro'
bash scripts/test-ios.sh 'iPhone Duo'
```

UI 测试覆盖中英文、添加账号、备份确认、恢复入口与旋转，并将截图存入 `.xcresult`。测试 fixture 仅编译到 Debug 模拟器，必须显式传入 `--ui-testing`；不访问真实 Keychain、磁盘或 iCloud，也不会进入真机或 Release 的验证流程。

2026-10-28 已在 iPhone 18 Pro（iOS 27.0）和 iPhone Duo（iOS 27.1）各执行 4 项 UI 测试，全部通过。已使用 Device Hub 的 Closed/Open 控制验证 Duo 实际闭合时显示单栏、展开时显示双栏，并保留当前账号。分屏窄窗口和真机仍待验证，旋转测试不替代折叠测试。结果与截图位于 `TestEvidence/`。

## iCloud 配置

1. 使用自己的签名团队及唯一 bundle ID，启用 iCloud / CloudKit capability。
2. 将项目 entitlements 和 `Infrastructure.swift` 的容器标识同时替换为自己的容器。
3. 在开发环境验证 `EncryptedVault` record type 的 `payload`（Bytes）字段。发布前部署 CloudKit schema 到生产环境。
4. 用同一 Apple 账户的两台设备验证密文和同步钥匙串的乱序到达，以及无网络、iCloud 登出、记录冲突等场景。

服务名、账号名与 TOTP 参数均位于密文内。服务端不持有恢复密钥。文件备份密钥与 iCloud 密钥相互独立。恢复密钥单独存在不能恢复缺失的文件；复制 TOTP 种子也不会撤销旧手机，撤销必须在对应网站重新绑定。

## 工程结构

- `Sources/AuthenticatorCore`：OTP、导入校验、加密、原子存储协议、合并和自适应策略。
- `Sources/AuthenticatorApplication`：通过依赖注入测试的应用状态和恢复事务。
- `Still`：SwiftUI 界面、原生系统适配、资源和权限配置。
- `Tests`：单元测试；`StillUITests`：原生 UI 测试。
- `scripts/generate_project.py`：无第三方依赖的可重复 Xcode 工程生成器。
- `scripts/generate_resources.py`：String Catalog 与明暗模式颜色的源定义。

修改工程文件清单或翻译源后，分别重新运行对应生成器。无需 CocoaPods、外部 Swift Package 或自建服务器。
