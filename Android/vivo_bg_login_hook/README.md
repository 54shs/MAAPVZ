# vivo 渠道后台模式登录适配（LSPosed 模块）

适用于 **MaaPVZ Android 1.6.1 / MaaFwApp 0.2.3-alpha.113 / vivo 服务安全插件 7.8.9.0**
（实测机：vivo V2505A，Android 16）。

## Release 下载

**[vivo 渠道服后台登录卡住解决方案 v1.0](https://github.com/54shs/MAAPVZ/releases/tag/vivo-bg-login-fix-v1.0)**
（Release 同时附了 `vivo_bg_login_hook.apk`、`star_game_ref_v0.json` 和打包好的 zip）。

## 问题

vivo 渠道下用 **前台模式** 启动游戏能秒登；切到 **后台模式**（MaaFw 虚拟屏）后，游戏只停在启动图，
vivo 的 `UnionActivity` 一闪就自己 finish，等 3 分钟也不会出现登录页。

抓 vivo SDK 日志后确认：后台模式下 `Helpers.isForeground()` 读到默认屏顶层是 `com.aliothmoon.maafw.pvz`，
于是返回 `false`；SDK 走了 `isBackground=true` 的登录分支，`UnionActivity` 在 `onCreate` 就 finish 了，
游戏一直等不到登录结果。这不是 MAAPVZ 的 OCR 漏了「登录」按钮。

## 这个模块做什么

只 hook vivo 服务安全插件（`com.vivo.sdkplugin`）里的两个判断方法，对游戏包
`com.popcap.pvz2cthdbbg` 固定返回 `true`：

| 混淆类 | 方法 | 语义 |
| --- | --- | --- |
| `qp2` | `o0000oo(Context, String)` | `Helpers.isForeground` |
| `qp2` | `OooO(Context, String, boolean)` | `Helpers.isForegroundCompat` |

于是 vivo SDK 把虚拟屏里的游戏当作前台，走正常的秒登路径。只影响这一个游戏包，其他应用仍走 SDK 原逻辑。

模块还依赖本分支对
`assets/resource/pipeline/star_game/star_game_ref_v0.json` 的修改：`打开pvz_中转` 的 `timeout`
从默认 20 秒放宽到 180 秒。vivo 登录链路中间会多一次服务器通讯，20 秒余量太紧，慢机会再次被误判失败。
**两个都要生效**：APK 模块 + 这份 pipeline。

## 安装

1. 安装 `dist/vivo_bg_login_hook.apk`。
2. 打开 **LSPosed 管理器 → 模块**，启用「MaaPVZ vivo 后台登录适配」。
3. 在这个模块的 **作用域** 里只勾选 `com.vivo.sdkplugin`（不需要勾 MaaPVZ）。
4. **软重启作用域**：强制停止 `com.vivo.sdkplugin`（或 LSPosed 里的「重启应用」），让 vivo SDK 进程重新加载模块。
   不需要重启手机。之后再点 MaaPVZ 的「开始登录」。
5. 确认 MaaPVZ 用的是本分支带 180 秒超时的 `star_game_ref_v0.json`（发布版 APK 内仍是原来的 20 秒）。
   在手机上可以直接把本分支里的
   `assets/resource/pipeline/star_game/star_game_ref_v0.json`
   覆盖到已解压资源
   `/sdcard/Android/data/com.aliothmoon.maafw.pvz/files/pi/resource/pipeline/star_game/star_game_ref_v0.json`。
   注意：MaaPVZ 更新 / 重新解压资源后会被覆盖，需要重新覆盖。

Linux 上想让 MaaPVZ 进程重新连接，也可以只强制停止 MaaPVZ（`adb shell am force-stop com.aliothmoon.maafw.pvz`）再打开；
这不影响模块。LSPosed 作用域修改后，只需让 `com.vivo.sdkplugin` 进程重启即可。

## 已验证的现象

- 未启用 hook：后台 `开始登录` 一直停在启动图，180 秒超时失败；日志里 `UnionActivity` 在 `onCreate` 立即结束。
- 用 Frida 临时注入相同 hook：`开始登录` 从「一直卡启动图」变成
  `点击开始游戏 → 服务器通讯 → 关门… → 主界面`，任务 **COMPLETED，用时 1 分 22 秒**。
- 模块本体采用同一 hook；安装并加作用域、软重启 zygote 后，后台 `开始登录` 实测 **COMPLETED（用时 1 分 02 秒）**，随后正常进入「签到」任务。

## 目录

```
AndroidManifest.xml          LSPosed 模块清单（xposedmodule 元数据）
assets/xposed_init           入口类声明
src/.../Hook.java            hook 源码
dist/vivo_bg_login_hook.apk  已签名安装包
keystore/                   模块自己的测试签名（密码 android）
build.ps1                    Windows 下重新打包（需 Android SDK + JDK）
libs/api-82.jar              Xposed API（构建时下载）
```

## 重新打包

```powershell
# 需要 Android SDK（platform + build-tools）与 JDK 17+
$env:ANDROID_HOME = 'D:\Android\sdk'
./build.ps1
```

APK 包名是 `com.maapvz.vivohook`。签名沿用 `keystore/maapvz.keystore`（storepass/keypass 都是 `android`），
这样可以直接覆盖安装旧版本，LSPosed 里已有的启用状态和作用域不会丢。

## 限制 / 注意

- 混淆名 `qp2` / `o0000oo` / `OooO` 是 **vivo 服务安全插件 7.8.9.0** 的名字。vivo 更新这个插件后若改了名，
  需要重新对照（用 `dexdump` 找 `isForeground, topPackageName =` 所在的类和方法即可）。
- 只针对 vivo 渠道包 `com.popcap.pvz2cthdbbg`。其它渠道不需要也不会命中。
- 这是 LSPosed 模块，需要手机有 LSPosed（本机为 Zygisk LSPosed + KernelSU）。
  没有 LSPosed 的环境无法使用。
- 如果不生效，先看 LSPosed 日志里有没有 `MaaPVZ vivo background-login hook installed: com.vivo.sdkplugin`；
  并确认作用域勾对了、`com.vivo.sdkplugin` 进程在勾选之后重启过。

## 排查记录

关键 logcat（正常后台启动、未 hook）：

```
22:09:49.540 wm_create_activity ... com.vivo.sdkplugin/.core.compunctions.activity.UnionActivity
22:09:50.118 wm_finish_activity ... UnionActivity ... app-request
22:09:50.126 wm_create_activity ... UnionActivity
22:09:50.134 wm_finish_activity ... UnionActivity ... app-request
```

vivo SDK 自身日志（打开 `persist.sys.log.ctrl=yes` 或用 Frida 截获后）：

```
Helpers | isForeground, topPackageName = com.aliothmoon.maafw.pvz clientPkgName = com.popcap.pvz2cthdbbg
LoginPageUtils | isBackground = true
UnionActivity | FakeType = 25
FakeActivity | finish ... fakeType:25
UnionActivity | UnionActivity finish for unknown fake type! fakeType = 2
```

hook 之后（`orig=false -> true`）`开始登录` 正常完成。
