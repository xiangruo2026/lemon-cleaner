# 柠檬

柠檬是独立的 macOS 菜单栏应用，用来看这台 Mac 的占用，并做保守的清理和内存释放。它不使用 `com.tencent.*` 标识，可以和已安装的腾讯柠檬清理同时存在。

只支持 **macOS 27**。需要 Xcode 27（macOS 27 SDK）。

## 能做什么

菜单栏显示单色柠檬图标、CPU 占用和 CPU 温度。点开后面板里有：

- CPU 占用
- CPU 温度
- 风扇转速
- 内存，以及占内存最多的前 5 个应用
- 磁盘
- 网络上传和下载

没有电池。面板底部只有「设置」和「退出」。

清理放在读数下面：打开面板时统计用户缓存和日志里可清理的大小，点「清理」会把这些项移到废纸篓，而不是直接永久删除。内存那一行有「释放」。释放会在你确认后运行一次系统的 `purge`，系统会要求输入管理员密码。不做后台定时扫描。

三种风格可以在设置里切换，默认是分段条：

- 简洁列表
- 圆环
- 分段条

界面跟随系统的浅色和深色。面板透明度可以调。圆环风格在面板打开且设置开启时显示四色流光彗星（沿圆角矩形等弧长边框移动）。可在设置中关闭；面板关闭时停止动画。

桌面小组件有小号、中号、大号，跟随当前风格。中号和大号在内存旁有一个小「释放」；小号没有。小组件允许系统去掉背景，这样在「系统设置 → 外观 → 图标与小组件样式」里选「透明」时可以变成透明玻璃。

版本号是 1.0.1。设置里可以对照本仓库的 GitHub Releases 手动检查更新；每天自动检查默认关闭。没有常驻的更新进程。

## 下载和安装

- 安装包：[ningmeng-1.0.1.dmg](https://github.com/xiangruo2026/lemon-cleaner/releases/download/ningmeng-v1.0.1/ningmeng-1.0.1.dmg)
- 发布页：[柠檬 1.0.1（预览版）](https://github.com/xiangruo2026/lemon-cleaner/releases/tag/ningmeng-v1.0.1)

安装包是临时签名（ad-hoc）。第一次打开时，在访达里对「柠檬」按住 Control 点按，再选择「打开」。点「释放」时会弹出管理员密码。

## 在 Xcode 里编译

1. 安装 Xcode 27，并确认命令行工具指向它。
2. 打开 `Ningmeng/Ningmeng.xcodeproj`。
3. 选择 scheme **Ningmeng**，目标选「My Mac」。
4. 用 Release 运行或归档。部署目标是 macOS 27.0。

产物是 `Ningmeng.app`，显示名称是「柠檬」。小组件扩展会嵌进应用里。

## CI

工作流是 [`.github/workflows/ningmeng.yml`](../.github/workflows/ningmeng.yml)。在 `ningmeng-monitor` 的 push、指向该分支或 `master` 的 pull request，以及手动 `workflow_dispatch` 时运行。Runner 标签是 `xcode-27`。

通过后会检查百分比格式化不会卡住，做未使用资源检查、临时签名，并上传 `ningmeng-1.0.1.dmg`。

## 相关应用

同仓库的另一个独立应用是 [青零 1.0.0](https://github.com/xiangruo2026/lemon-cleaner/releases/tag/qingling-v1.0.0)。
