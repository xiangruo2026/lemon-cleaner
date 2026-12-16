# 青零

青零是独立的 macOS 清理工具，和菜单栏监控「柠檬」是姊妹应用。界面是中文。它只在你打开时工作：没有菜单栏图标，没有后台扫描，关掉窗口就退出。

可以做这些事：

- 垃圾清理：系统垃圾、开发工具、上网垃圾、应用垃圾
- 磁盘空间分析：只读，不在这里删除
- 隐私清理：Safari、Chrome、Edge、Firefox 的历史、下载记录、Cookie、自动填充和本地存储
- 应用卸载
- 开机启动项：用户登录项和 `~/Library/LaunchAgents` 可以开关；系统级服务只读
- 设置里检查 GitHub Releases。发布标签用 `qingling-vX.Y.Z`。不自动下载，也不安装

清理、卸载和隐私记录都用 `FileManager.trashItem` 移入废纸篓，不直接删除。隐私记录会先复制到废纸篓里的「青零隐私备份」。不安装特权辅助程序，也不要管理员密码。需要 root 的位置会跳过或只读显示。

Bundle id：`io.github.xiangruo2026.qingling`。URL scheme：`qingling://clean`，也可以是 `space`、`privacy`、`uninstall`、`login`、`settings`。

## 本机构建

需要装有 macOS 27 SDK 的 Xcode。这个仓库在 Linux 上写完，没有在 Mac 上编过。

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

图标来自 `Artwork/qingling-logo-c.svg`（叶芽归零）。规则在 `Rules/clean-rules.json`，路径参考了原来的清理规则，并收成青零自己的一份。

完全磁盘访问权限在系统设置 → 隐私与安全性 → 完全磁盘访问权限里打开「青零」。没有授权时可以跳过，受保护的目录不会扫。

`qingling://clean` 可以由「柠檬」以后接上。这次没有改柠檬。
