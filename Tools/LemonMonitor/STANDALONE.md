# 独立菜单栏监控

`LemonMonitor.app` 可以单独打开。内存、磁盘、网速、内存释放、废纸篓清理、废纸篓监听和隐私保护界面都还在这个 app 里。主程序 `Tencent Lemon.app` 的清理功能没有删，登录项里也仍然带着一份 `LemonMonitor.app`。

不要同时运行两份。两边的 bundle id 都是 `com.tencent.LemonMonitor`，登录项标签都是 `com.tencent.LemonMonitor`。

## 打开和登录

Release 构建直接双击即可。程序会给自己写用户级登录项：

`~/Library/LaunchAgents/com.tencent.LemonMonitor.plist`

参数是可执行文件路径加上 `1023`（开机启动）。嵌在 `Tencent Lemon.app` 里的那一份不会写这个文件，继续用主程序安装到 `/Library/LaunchAgents` 的那份。

第一次打开独立 app 时，如果还没有废纸篓监听开关，会默认打开，并写入：

`~/Library/LaunchAgents/com.tencent.Lemon.trash.plist`

`WatchPaths` 是当前用户的 `~/.Trash`，触发时用参数 `trashChanged` 拉起当前这份 `LemonMonitor`。已经设过 `enable_trash_watch` 的话，按原值来，不会改回去。

## CPU 温度和风扇

菜单栏进程不读温度。路径是：

`McMonitorFuction` → `McCoreFunction` → XPC `MCCMD_GET_CPU_TEMP` / `MCCMD_GET_FAN_SPEED` → root 进程 `LemonDaemon` → `IOServiceOpen("AppleSMC")`。

Mac mini M6 的测点（`applem6` 和 `cpuTempKeyM6`）只在这个 daemon 里。风扇同样读 AppleSMC 的 `FNum` / `F%dAc`。

**假设（这台构建环境没有 Mac，没有实测）：** 当前 macOS 上，非 root 进程对 AppleSMC user client 调用 `IOServiceOpen` 会得到 `kIOReturnNotPrivileged`。本仓库没有 HID 或其他用户态温度实现。所以独立 app 继续依赖 root daemon，没有把 SMC 读取搬进菜单栏进程。Daemon 是 GPLv2，监控是 GPLv3，也不适合把 daemon 里的 SMC 源码抄进监控。

没有 daemon 时，温度显示 `--°C`，风扇为空。内存、磁盘、网速不依赖它。

安装（需要管理员）：

```bash
sudo ./install-daemon.sh
```

脚本把 `LemonDaemon` 放到 `/Library/Application Support/Lemon/LemonDaemon`，plist 放到 `/Library/LaunchDaemons/com.tencent.Lemon.plist`，并写入标记 `/Library/Application Support/Lemon/standalone-monitor`。

没有 `Tencent Lemon.app` 时，daemon 原来会把自己卸掉。有这个标记就继续驻留，对外的 Mach 服务仍是 `com.tencent.LemonDaemon`。卸掉辅助进程：

```bash
sudo ./uninstall-daemon.sh
```

这不会删除菜单栏 app，也不会删 `/Library/Application Support/Lemon` 里的其他数据。

`LMDaemonListenerDelegate` 里有 Team ID `88L2Q4487U` 的校验函数，但 `shouldAcceptNewConnection:` 目前没有调用它，连接仍会被接受。如果以后接上这段校验，ad-hoc 签名的 CI 包在连上正式签名的 daemon 时会被拒绝，需要用同一 Team ID 重新签名。

## 还没有处理的部分

- 没有把状态栏偏好页从主程序拆出来。显示哪些项目仍由原来的分布式通知和偏好决定；独立 app 用自己的默认值。
- 主程序偏好里“打开监控”仍启动 `Tencent Lemon.app` 里面的那一份，不会改去启动独立 app。
- 两份 app 的登录项标签相同。先装完整 Lemon、再打开独立 app，可能互相盖掉用户目录里的废纸篓 plist。
- CI 只做 ad-hoc 签名（`codesign --sign -`）。温度是否能在真机上读到，取决于本机是否装了这份带 M6 测点的 root daemon。
