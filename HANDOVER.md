# 交接文档 · 隐身进入直播间（进行中）

> 更新：2026-12-15 · 分支 `mod` · 已发布 v3.5.2+19

## 1. 目标

新增「隐身进入直播间」开关：开启后跳过进房时的 `roomEntryAction` 上报，主播端不再收到「某用户进入直播间」提示。默认关闭；关闭时行为与现状完全一致。只影响这一次上报，不动其它进房逻辑。

## 2. 根因（已确认）

- 提示来源：`LiveRoomController.onInit` 调用 `VideoHttp.roomEntryAction(roomId)`（项目记忆 #2290）。
- 全应用唯一进房上报点，改这一处即可。

## 3. 已完成改动（工作区，未提交）

| 文件 | 改动 |
|---|---|
| `lib/utils/storage_key.dart:171` | 新增 `SettingBoxKey.liveIncognitoEntry` |
| `lib/utils/storage_pref.dart` | 新增 `Pref.liveIncognitoEntry` getter |
| `lib/utils/default_settings.dart` | 默认值 `false` |
| `lib/pages/setting/models/video_settings.dart` | 设置项「隐身进入直播间」 |
| `lib/pages/live_room/controller.dart` | 抽出 `shouldReportRoomEntry` getter + `reportRoomEntry()`，`onInit` 改调 `reportRoomEntry()` |
| `test/utils/default_settings_test.dart` | 补默认值断言 |
| `test/pages/live_room/live_room_entry_test.dart` | 新增 6 用例（**当前编译失败，见 §4**） |

`shouldReportRoomEntry = Accounts.heartbeat.isLogin && !Pref.historyPause && !Pref.liveIncognitoEntry`（保留「未登录 / 暂停历史上报不上报」的既有行为）。

## 4. 已完成（2026-12-15）

- 测试修复：`Get.routing.args = 7734200`；另补 `GStorage.video` box（`LiveRoomController.onInit` → `PlPlayerController` 读 `Pref.playSpeedDefault`）。
- 全量测试 215 项通过；`flutter analyze` 0 error（160 info，均为既有）。
- Release APK 构建成功：`build/app/outputs/flutter-apk/app-release.apk`（73.9MB，12-15 12:33）。

## 5. 剩余步骤

1. ~~改测试~~ ✓
2. ~~全量测试 + analyze~~ ✓
3. ~~真机验证~~ ✓（25010PN30C 无线调试，覆盖安装保留数据；用户确认「可以了」）
4. ~~提交 + 推送 + 发版~~ ✓（v3.5.2+19）

**交接完毕，无剩余步骤。**

## 6. 环境 / 设备

- 仓库 `/home/busyo/Dev/PiliPlus-Max`，远端 `origin`（busyoGG/PiliPlus-Max），分支 `mod`。
- Flutter：`/home/busyo/fvm/versions/3.47.9/bin/flutter`。
- 设备：`25010PN30C`（arm64，常在）；问题设备 `2210132C`（无线调试端口每次变，需用户给 IP:端口）。
- 构建：`flutter build apk --release` → `build/app/outputs/flutter-apk/app-release.apk`。
- 发版流程：升版本 → 打 tag `v<version>` → 上传 `PiliPlus-Max-<version>-arm64.apk` 到 GitHub Release。

## 7. 约束（必须守住）

- 诊断日志默认关闭，正式版不带（#345）。
- 测试包签名与旧版一致，可覆盖安装保留数据（#2288）。
- 未收到实机验证的修复，不得表述为已解决（#2289）。
- 截图不作为证据，用播放/运行日志 + 源码（#339）。

## 8. 新增问题：时间点跳转慢（2026-12-15，工作区未提交）

- 现象：评论区时间点（及看点/简介/AI 总结/快进快退等程序化跳转）点击后迟迟不跳。
- 根因：`PlPlayerController.seekTo` 在 `isSeek=true` 时无条件 `await player.stream.buffer.first`；media_kit 的 buffer 流只在 mpv `demuxer-cache-time` 变化时发射，稳定播放时缓存到顶后数秒不变 → 跳转被拖 2–5 秒。进度条拖拽（isSeek=false）不受影响，所以只有评论区等入口慢。
- 修法（已改，未提交）：仅当 `player.state.buffering || player.state.buffer == Duration.zero` 时才等待首个缓冲事件。
- 验证：215 项测试通过、analyze 0 error、Release APK 已构建；待真机验证（#2289）。

## 9. 验证基线

- v3.5.1：209 项测试通过、analyze 0 error。
- 本次改动后预期：≥210 项（新增 6 用例）。
