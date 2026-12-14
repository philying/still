#!/usr/bin/env python3
"""Generate deterministic native String Catalog and adaptive asset colors. No dependencies."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
STRINGS = {
    'action.close': ('完成', 'Done'), 'action.ok': ('好', 'OK'), 'action.cancel': ('取消', 'Cancel'),
    'action.delete': ('移至最近删除', 'Move to Recently Deleted'), 'action.restore': ('恢复', 'Restore'),
    'lock.title': ('安心，随身。', 'Peace of mind, always.'),
    'lock.subtitle': ('你的数字生活，妥善安放。', 'Your digital life, safely kept.'),
    'lock.reason': ('解锁你的验证器账号', 'Unlock your authenticator accounts'),
    'lock.unlock': ('安全解锁', 'Unlock securely'),
    'home.title': ('安心，随身。', 'Peace of mind, always.'),
    'home.subtitle': ('每一个重要连接，妥善安放。', 'Every important connection, safely kept.'),
    'home.search': ('搜索账号', 'Search accounts'), 'home.empty': ('从第一个连接开始', 'Your first connection'),
    'home.emptyDetail': ('点击下方 ＋ 添加账号，或从“换手机”恢复。', 'Add an account with +, or restore through New iPhone.'),
    'home.noResults': ('没有找到匹配的账号', 'No matching accounts'),
    'code.title': ('验证码', 'VERIFICATION CODE'), 'code.copy': ('复制验证码', 'Copy code'),
    'code.hint': ('在你信任的网站或应用中使用', 'Use on a website or app you trust'),
    'code.choose': ('选择一个账号', 'Choose an account'), 'code.copied': ('验证码已复制', 'Code copied'),
    'code.seconds %lld': ('%lld 秒后更新', 'Refreshes in %lld seconds'),
    'add.title': ('添加账号', 'Add account'), 'add.headline': ('添加一个\n安心的连接。', 'One more account,\nsafely connected.'),
    'add.scanHint': ('在网站的二步验证设置中，找到绑定验证器的二维码。', 'Find the setup QR code in the website’s two-factor authentication settings.'),
    'add.scan': ('扫描二维码', 'Scan QR code'), 'add.manual': ('手动输入 / 确认信息', 'Enter or review details'),
    'add.issuer': ('服务名称', 'Service name'), 'add.account': ('账号', 'Account'), 'add.secret': ('设置密钥', 'Setup key'),
    'add.advanced': ('高级选项', 'Advanced options'), 'add.algorithm': ('算法', 'Algorithm'),
    'add.digits': ('验证码位数', 'Code digits'), 'add.period %lld': ('更新周期：%lld 秒', 'Refresh interval: %lld seconds'),
    'add.scanned': ('已识别二维码，请核对账号后点右上角「添加」。', 'QR code scanned. Check the account, then tap Add.'),
    'add.rescan': ('重新扫描', 'Scan again'),
    'add.save': ('添加', 'Add'), 'camera.unavailable': ('相机不可用', 'Camera unavailable'),
    'camera.settings': ('请在系统设置中允许相机访问，或返回手动输入密钥。', 'Allow camera access in Settings, or enter your setup key manually.'),
    'settings.title': ('设置', 'Settings'), 'settings.preferences': ('偏好设置', 'Preferences'),
    'settings.language': ('语言', 'Language'), 'language.system': ('跟随系统', 'System default'),
    'settings.protection': ('保护与恢复', 'Protection & recovery'),
    'settings.cloudDetail': ('手动同步会合并本机与 iCloud 中的账号，包括服务名、账号、验证密钥、生成规则和删除记录。数据在本机加密，解密密钥通过 iCloud 钥匙串同步。动态验证码在本机生成。修改账号后请再次同步。', 'Manual sync merges accounts on this device and in iCloud, including service names, accounts, setup keys, code settings and deletions. Data is encrypted on this device. The encryption key syncs via iCloud Keychain. Codes are generated locally. Sync again after changes.'),
    'sync.notConfigured': ('仅保存在本机 · 尚未设置云端恢复', 'On this device · Cloud recovery not set up'),
    'sync.pending': ('有更新等待同步', 'Changes waiting to sync'), 'sync.complete': ('已同步至 iCloud', 'Synced to iCloud'),
    'sync.working': ('正在同步…', 'Syncing…'), 'sync.failed': ('同步未完成 · 本机账号仍可使用', 'Sync incomplete · Local accounts remain available'),
    'sync.now': ('立即同步至 iCloud', 'Sync to iCloud now'),
    'migration.short': ('换手机', 'New iPhone'), 'migration.title': ('换手机与恢复', 'Transfer & restore'),
    'migration.headline': ('换一部手机，\n安心照旧。', 'A new phone.\nThe same peace.'),
    'migration.intro': ('把重要的连接，带去新设备。', 'Bring your important connections to a new device.'),
    'migration.method': ('恢复方式', 'Restore method'), 'migration.cloud': ('从 iCloud 恢复', 'Restore from iCloud'),
    'migration.local': ('从旧 iPhone 迁移', 'Transfer from old iPhone'), 'migration.file': ('从加密备份恢复', 'Restore from encrypted backup'),
    'migration.cloudDetail': ('使用同一 Apple 账户，完成系统验证并等待密钥同步。恢复会与本机账号合并。', 'Use the same Apple Account and wait for key synchronization. Restored accounts merge with your local accounts.'),
    'migration.localDetail': ('在旧 iPhone 创建加密备份，通过“文件”的共享菜单使用隔空投送。新机打开备份后输入独立保存的恢复密钥。此版本使用文件迁移。', 'Create an encrypted backup on your old iPhone. Share it using AirDrop from Files, then import it on your new iPhone with your separately saved recovery key. This version uses file transfer.'),
    'migration.fileDetail': ('准备备份文件与恢复密钥，两者缺一不可。', 'You need both your backup file and recovery key.'),
    'migration.restore': ('恢复账号', 'Restore accounts'), 'migration.complete': ('恢复完成', 'Restored'),
    'migration.verify': ('请实际登录一个重要账号，验证成功后再清理旧手机。', 'Test an important sign-in before clearing your old iPhone.'),
    'migration.keepOld': ('迁移不会让旧手机上的验证码失效。如需撤销旧密钥，请在对应网站重新绑定二步验证。', 'Transfer does not revoke old codes. To revoke old keys, set up two-factor authentication again on each website.'),
    'backup.title': ('加密备份', 'Encrypted backup'), 'backup.headline': ('为安心，\n多留一条路。', 'An extra\nway home.'),
    'backup.detail': ('备份文件使用独立的随机恢复密钥加密。请将文件与恢复密钥分开保存。', 'Your backup uses its own random recovery key. Store the file and recovery key separately.'),
    'backup.recoveryKey': ('恢复密钥', 'Recovery key'), 'backup.confirmKey': ('我已将恢复密钥安全保存在其他地方', 'I saved the recovery key in a separate, safe place'),
    'backup.export': ('保存加密备份文件', 'Save encrypted backup'), 'backup.create': ('创建加密备份', 'Create encrypted backup'),
    'backup.exported': ('文件已保存', 'File saved'),
    'backup.warning': ('关闭此页面后不再显示本次恢复密钥。丢失文件或密钥将无法恢复。', 'This recovery key disappears when you leave this screen. You cannot restore without both the file and key.'),
    'restore.title': ('导入备份', 'Import backup'), 'restore.file': ('备份文件', 'Backup file'),
    'restore.choose': ('选择加密备份文件', 'Choose encrypted backup'), 'restore.selected': ('文件已选择 · 重新选择', 'File selected · Choose another'),
    'restore.keyPlaceholder': ('输入独立保存的恢复密钥', 'Enter your recovery key'),
    'restore.detail': ('导入前会验证完整性。失败不会替换现有账号，重复导入会按账号标识合并。', 'Integrity is checked before import. Failed imports leave existing accounts intact. Repeated imports merge by account ID.'),
    'deleted.title': ('最近删除', 'Recently Deleted'), 'deleted.empty': ('没有已删除的账号', 'No deleted accounts'),
    'error.title': ('暂时无法完成', 'Unable to complete'),
    'error.missingKey': ('本机密钥缺失或数据无法解锁。请从 iCloud 或独立加密备份恢复；恢复成功前，原文件会保留且禁止新增账号。', 'The local key is missing or data cannot be unlocked. Restore from iCloud or an encrypted backup. The original file is preserved and adding accounts is disabled until recovery succeeds.'),
    'error.unlock': ('解锁失败。请确认设备已设置密码。若本机密钥不可用，请使用独立备份恢复，原数据不会被覆盖。', 'Could not unlock. Set a device passcode and try again. If the local key is missing, recover using an independent backup. Existing data is preserved.'),
    'error.save': ('保存失败，请稍后重试。原有数据未被替换。', 'Could not save. Please try again. Your existing data is preserved.'),
    'error.code': ('无法生成验证码，请检查账号参数与设备时间。', 'Could not generate a code. Check account settings and device time.'),
    'error.qr': ('未识别到支持的 TOTP 二维码，请重试或手动输入。', 'This is not a supported TOTP QR code. Try again or enter the setup key manually.'),
    'error.duplicate': ('这个账号已经存在。', 'This account already exists.'),
    'error.account': ('请检查账号、Base32 密钥和验证码参数。', 'Check the account, Base32 setup key and code parameters.'),
    'error.sync': ('同步未完成。请稍后重试，或先导出加密备份。', 'Sync could not finish. Try again later or export an encrypted backup.'),
    'error.cloudAccount': ('请在系统设置中登录 Apple 账户，并允许 STILL 使用 iCloud。', 'Sign in to your Apple Account in Settings and allow STILL to use iCloud.'),
    'error.cloudNetwork': ('无法连接到 iCloud，请检查网络后重试。', 'Cannot reach iCloud. Check your connection and try again.'),
    'error.cloudQuota': ('iCloud 空间不足，请释放空间后重试。', 'Free up space in iCloud and try again.'),
    'error.cloudConfiguration': ('iCloud 未接受此版本的同步请求。请先导出加密备份，并向开发者反馈。', 'iCloud rejected this version’s sync request. Export an encrypted backup and contact the developer.'),
    'error.cloudConflict': ('云端账号已变更，请再次同步以合并最新内容。', 'Accounts changed in iCloud. Sync again to merge the latest changes.'),
    'error.cloudKey': ('已有云端备份，解密密钥尚未同步。请确认两台设备使用同一 Apple 账户并开启 iCloud 钥匙串，稍后重试。', 'The backup key has not arrived. Use the same Apple Account with iCloud Keychain on both devices and try again later.'),
    'error.cloudDecrypt': ('无法解密云端备份。请保留旧设备，并从旧设备导出加密备份。', 'Cannot decrypt the iCloud backup. Keep the old device and export an encrypted backup from it.'),
    'error.noCloudBackup': ('此 Apple 账户下暂无备份。请先在旧设备上同步。', 'No backup was found for this Apple Account. Sync from the old device first.'),
    'error.cloudUnavailable': ('iCloud 暂时无法使用，请稍后重试。', 'iCloud is temporarily unavailable. Try again later.'),
    'error.restoreCloud': ('尚无法恢复。请检查同一 Apple 账户的 iCloud 数据与钥匙串同步，稍后再试，或导入加密备份。', 'Could not restore yet. Check iCloud and Keychain synchronization for the same Apple Account, or import an encrypted backup.'),
    'error.backup': ('备份未完成，请重试并确认文件已保存。', 'Backup did not complete. Try again and confirm the file was saved.'),
    'error.restoreFile': ('文件或恢复密钥无效，或文件已损坏。现有账号没有改变。', 'The file or recovery key is invalid, or the file is damaged. Existing accounts are unchanged.'),
    'membership.trialUntil': ('免费试用至', 'Free trial until'),
    'membership.expired': ('免费试用已结束', 'Your free trial has ended'),
    'membership.unavailable': ('暂时无法读取试用状态', 'Trial status unavailable'),
    'membership.retry': ('重新检查', 'Check again'),
    'membership.title': ('STILL 月度订阅', 'STILL Monthly'),
    'membership.benefits': ('订阅即可添加账号、使用验证码，并将加密账号同步到 iCloud。订阅到期后，仍可备份和迁移已有账号。', 'Subscribe to add accounts, use verification codes, and sync your encrypted accounts to iCloud. Backup and transfer stay available when your subscription ends.'),
    'membership.view': ('查看月度方案', 'View monthly plan'),
    'membership.manage': ('管理订阅', 'Manage subscription'),
    'membership.restore': ('恢复购买', 'Restore purchases'),
    'membership.none': ('此 Apple 账户当前没有有效订阅。', 'This Apple Account has no active subscription.'),
    'membership.pending': ('购买正在等待批准。批准后将自动开通。', 'Your purchase is awaiting approval. Access starts once it is approved.'),
    'membership.failed': ('无法确认购买，请稍后重试或恢复购买。', 'Your purchase could not be verified. Try again or restore purchases.'),
    'membership.privacy': ('隐私政策', 'Privacy policy'),
    'membership.privacyDetail': ('STILL 在本机生成验证码，并加密保存账号和验证密钥。启用 iCloud 同步后，加密备份会保存到你的私人 iCloud 容器，加密密钥通过 iCloud 钥匙串同步。导出的备份文件由你自行保管。Apple 处理订阅付款，STILL 通过 App Store 验证订阅状态。', 'STILL generates codes on your device and encrypts stored accounts and authentication secrets. When you sync with iCloud, an encrypted backup is stored in your private iCloud container and its encryption key syncs via iCloud Keychain. You control exported backup files. Apple processes subscription payments. STILL verifies subscription access with the App Store.'),
    'NSCameraUsageDescription': ('扫描二步验证二维码，添加验证器账号。', 'Scan a two-factor setup QR code to add an authenticator account.'),
    'NSFaceIDUsageDescription': ('验证你的身份，保护验证码与加密备份。', 'Verify your identity to protect codes and encrypted backups.'),
}

if __name__ == '__main__':
    resources = ROOT / 'Still' / 'Resources'
    resources.mkdir(parents=True, exist_ok=True)
    catalog = {'sourceLanguage': 'en', 'strings': {}, 'version': '1.0'}
    for key, (zh, en) in STRINGS.items():
        if key.startswith('NS'):
            continue
        catalog['strings'][key] = {'localizations': {language: {'stringUnit': {'state': 'translated', 'value': text}} for language, text in [('zh-Hans', zh), ('en', en)]}}
    (resources / 'Localizable.xcstrings').write_text(json.dumps(catalog, ensure_ascii=False, indent=2) + '\n')
    for language, index in [('zh-Hans', 0), ('en', 1)]:
        directory = resources / f'{language}.lproj'
        directory.mkdir(exist_ok=True)
        (directory / 'InfoPlist.strings').write_text('\n'.join(f'"{key}" = "{values[index]}";' for key, values in STRINGS.items() if key.startswith('NS')) + '\n')
    colors = {'Paper': ('f5f3ee', '22261f'), 'Ink': ('2e4035', 'e4e9df'), 'Sage': ('465e40', 'cad8b9'), 'Soft': ('e9eddf', '35412f'), 'Panel': ('fffefb', '2b3127'), 'Muted': ('687463', 'aab69f')}
    assets = resources / 'Colors.xcassets'
    assets.mkdir(exist_ok=True)
    (assets / 'Contents.json').write_text(json.dumps({'info': {'author': 'xcode', 'version': 1}}))
    for name, values in colors.items():
        directory = assets / f'{name}.colorset'
        directory.mkdir(exist_ok=True)
        entries = []
        for index, value in enumerate(values):
            components = {component: f'{int(value[offset:offset+2], 16)/255:.6f}' for component, offset in [('red', 0), ('green', 2), ('blue', 4)]}
            entry = {'idiom': 'universal', 'color': {'color-space': 'srgb', 'components': {**components, 'alpha': '1.000'}}}
            if index:
                entry['appearances'] = [{'appearance': 'luminosity', 'value': 'dark'}]
            entries.append(entry)
        (directory / 'Contents.json').write_text(json.dumps({'colors': entries, 'info': {'author': 'xcode', 'version': 1}}, indent=2))
    print(f'Generated {len(catalog["strings"])} bilingual strings and {len(colors)} adaptive colors.')
