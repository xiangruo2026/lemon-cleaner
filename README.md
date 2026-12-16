# 青零

这个分支是独立的 macOS 清理应用 **青零**。源码在 [Qingling/](Qingling/)，说明也在 [Qingling/README.md](Qingling/README.md)。

本仓库是腾讯柠檬清理（lemon-cleaner）的 fork。青零只保留并重写了清理这一半，没有菜单栏监控。姊妹应用「柠檬」的预览版在 [ningmeng-v1.0.0](https://github.com/xiangruo2026/lemon-cleaner/releases/tag/ningmeng-v1.0.0)。

## 下载

预览版 1.0.0，只支持 macOS 27。

- 安装包：<https://github.com/xiangruo2026/lemon-cleaner/releases/download/qingling-v1.0.0/qingling-1.0.0.dmg>
- 发布页：<https://github.com/xiangruo2026/lemon-cleaner/releases/tag/qingling-v1.0.0>

这个包是临时签名。第一次打开时，在访达里对「青零」按住 Control 点按（或右键），选择「打开」。

需要授予「完全磁盘访问权限」，才能扫描废纸篓、邮件和 Safari 等受保护的位置。可以先跳过，那些位置不会扫描。

## 做什么

界面是中文。关掉窗口就退出，没有菜单栏图标，也没有后台扫描。

- 垃圾清理：系统垃圾、开发工具、上网垃圾、应用垃圾
- 磁盘空间分析：只读，不在这里删除
- 隐私清理：Safari、Chrome、Edge、Firefox
- 应用卸载
- 开机启动项：用户登录项和 `~/Library/LaunchAgents` 可以开关；系统级服务只读

清理、卸载和隐私记录都移入废纸篓，不直接删除。不安装守护进程，也不要管理员密码。需要 root 的位置会跳过或只读显示。

`qingling://clean` 会打开垃圾清理页。也可以用 `qingling://space`、`privacy`、`uninstall`、`login`、`settings`。

## 本地构建

需要带 macOS 27 SDK 的 Xcode。打开 `Qingling/Qingling.xcodeproj`，scheme 选 Qingling，签名保持手动、团队留空，然后 Run。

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

打包工作流是 [`.github/workflows/qingling.yml`](.github/workflows/qingling.yml)，只用免费的 `xcode-27` 运行器。发布标签是 `qingling-vX.Y.Z`。
