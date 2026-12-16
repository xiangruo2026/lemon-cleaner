# 青零

青零是独立的 macOS 清理工具，和菜单栏监控「柠檬」是姊妹应用。柠檬的预览版在 [ningmeng-v1.0.0](https://github.com/xiangruo2026/lemon-cleaner/releases/tag/ningmeng-v1.0.0)。

界面是中文，只支持 macOS 27。它只在你打开时工作：没有菜单栏图标，没有后台扫描，关掉窗口就退出。

## 下载

预览版 1.0.0：

- 安装包：<https://github.com/xiangruo2026/lemon-cleaner/releases/download/qingling-v1.0.0/qingling-1.0.0.dmg>
- 发布页：<https://github.com/xiangruo2026/lemon-cleaner/releases/tag/qingling-v1.0.0>

这个包是临时签名。第一次打开时，在访达里对「青零」按住 Control 点按（或右键），选择「打开」。

然后在「系统设置 → 隐私与安全性 → 完全磁盘访问权限」里打开「青零」。没有授权也可以继续用，废纸篓、邮件和 Safari 等受保护的位置会跳过。

## 功能

- 垃圾清理：系统垃圾、开发工具、上网垃圾、应用垃圾
- 磁盘空间分析：只读，不在这里删除
- 隐私清理：Safari、Chrome、Edge、Firefox 的历史、下载记录、Cookie、自动填充和本地存储
- 应用卸载
- 开机启动项：用户登录项和 `~/Library/LaunchAgents` 可以开关；系统级服务只读
- 设置里对照 GitHub Releases 检查更新。标签用 `qingling-vX.Y.Z`。不自动下载，也不安装

清理、卸载和隐私记录都用 `FileManager.trashItem` 移入废纸篓，不直接删除。隐私记录会先复制到废纸篓里的「青零隐私备份」。不安装守护进程，也不要管理员密码。需要 root 的位置会跳过或只读显示。

Bundle id：`io.github.xiangruo2026.qingling`。

`qingling://clean` 打开垃圾清理页。也可以用 `qingling://space`、`privacy`、`uninstall`、`login`、`settings`。装好之后，「柠檬」可以用这个链接打开青零。

## 本机构建

需要装有 macOS 27 SDK 的 Xcode。

1. 用 Xcode 打开 `Qingling/Qingling.xcodeproj`。
2. 选 scheme「Qingling」，目标选「My Mac」。
3. 签名保持手动、团队留空即可。工程没有打开沙盒，也没有注入基础 entitlements。
4. Run。

命令行：

```bash
xcodebuild \
  -project Qingling/Qingling.xcodeproj \
  -scheme Qingling \
  -configuration Debug \
  -destination 'platform=macOS' \
  CODE_SIGN_STYLE=Manual \
  CODE_SIGN_IDENTITY="-" \
  CODE_SIGNING_ALLOWED=YES \
  CODE_SIGNING_REQUIRED=NO \
  DEVELOPMENT_TEAM="" \
  CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO \
  build
```

图标来自 `Artwork/qingling-logo-c.svg`（叶芽归零）。规则在 `Rules/clean-rules.json`。

## CI

打包工作流是 [`.github/workflows/qingling.yml`](../.github/workflows/qingling.yml)。它在免费的 `xcode-27` 运行器上做 Release 构建、临时签名，并上传 `qingling-1.0.0.dmg`。不会自动创建 GitHub Release。
