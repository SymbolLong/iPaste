# 设计：Debug 本地化运行 + iCloud 同步保留为开关

日期：2026-06-18
分支：`feature/local-only-debug-sync`

## 背景

iPaste 是 Clipaste 的品牌重命名复刻，代码层面已完成且可编译。开发者使用**免费 Apple ID**，无法签名带有 iCloud/CloudKit 与推送能力的 App，导致无法在本机用 Xcode `⌘R` 运行。

开发者未来可能升级为付费开发者账号，因此**不删除同步功能**，只需在本机开发场景下让 App 可签名运行，并把 iCloud 同步保留为一个默认关闭的开关。

## 目标

1. **现在**：免费账号在本机用 Debug 构建可签名、可 `⌘R` 运行。
2. **未来**：升级付费账号后，打 Release 包，iCloud 同步功能原样可用。
3. iCloud 同步保留为设置中的开关，默认关闭，相关代码一行不删。

## 非目标

- 不删除 `ClipboardRuntimeStore` 的同步机制、诊断、preflight 等代码。
- 不改动数据层主干架构。
- 不处理付费账号签名流程本身（由开发者在 Xcode 中选 Team 完成）。

## 关键约束与现状

- **签名约束**：免费账号能签名的前提是 entitlements 中不含 iCloud/CloudKit/推送能力。这与「entitlements 携带 iCloud 能力」在同一份签名配置下互斥。
- 工程天生有两套 entitlements：Debug 用 `clipaste/clipaste.entitlements`，Release 用 `clipaste/clipaste-release.entitlements`（见 `iPaste.xcodeproj/project.pbxproj:325,373`）。
- 同步开关**已默认关闭**：`isSyncEnabled` 读 `UserDefaults.bool(forKey: "enable_icloud_sync")`，未设置即 `false`（`ClipboardRuntimeStore.swift:74`）。
- **已有自动回退**：云端运行时初始化失败时自动回退本地并将开关置回 false（`ClipboardRuntimeStore.swift:102-128`）。
- 容器工厂按开关决定 `cloudKitDatabase: syncEnabled ? .automatic : .none`（`ClipboardModelContainerFactory.swift`）。

## 方案

利用 Debug / Release 两套 entitlements 分离，达成「本机 Debug 无 iCloud、Release 保留 iCloud」。

### 改动 1（核心）：Debug entitlements 去掉 iCloud/推送能力

文件：`clipaste/clipaste.entitlements`

- 删除：`com.apple.developer.icloud-container-identifiers`
- 删除：`com.apple.developer.icloud-services`
- 删除：`com.apple.developer.aps-environment`
- **保留**：`com.apple.security.temporary-exception.mach-lookup.global-name`（Sparkle 的 XPC 服务，删了会影响更新组件）

结果：免费账号自动签名不再因 CloudKit/推送能力失败，可 `⌘R`。

### 改动 2：Release entitlements 完全不动

文件：`clipaste/clipaste-release.entitlements` — 保持现状（含 iCloud + CloudKit + 推送）。未来付费账号打 Release 包，同步原样可用。

### 改动 3（体验保护）：构建能力开关，单一事实来源

定义一个编译期能力标志，作为「本构建是否支持 iCloud 同步」的唯一判断依据。Debug 构建默认定义了 `DEBUG`，与「Debug entitlements 无 iCloud」一致：

```swift
// 建议放在 ClipboardModelContainerFactory 或一个独立的能力定义处
static var isCloudSyncAvailable: Bool {
    #if DEBUG
    return false   // 本机 Debug 构建：entitlements 无 iCloud
    #else
    return true    // Release 构建：entitlements 含 iCloud
    #endif
}
```

用途：
- **设置 UI**（`AdvancedSettingsView.swift` 的 `dataSyncSection`）：当 `isCloudSyncAvailable == false` 时，把 "Sync via iCloud" 开关显示为**禁用态**，并附说明文案（含义：当前为本机开发构建，iCloud 同步在 Release 版可用）。不再让用户点开后静默回退而误以为坏了。
- **防御性**（可选）：`ClipboardRuntimeStore.setSyncEnabled` 在 `isCloudSyncAvailable == false` 时直接忽略开启请求并记一条诊断；由于初始化已有回退保护，此为额外保险。

### 不改动的部分

- 同步全部业务代码（`ClipboardRuntimeStore` 的 `rebuildRuntime`、诊断、`CloudSyncAvailabilityService`、`CloudSyncErrorFormatter` 等）保留。
- 数据层、视图注入、`StorageManager` 等不动。

## 验收标准

1. 免费账号在 Xcode 选自己的个人 Team 后，Debug 构建可签名并 `⌘R` 启动（无 CloudKit/推送 provisioning 报错）。
2. 启动后默认本地存储，剪贴板监听、面板、快捷键等核心功能正常。
3. 设置中 "Data Sync" 开关在 Debug 版显示为禁用 + 说明；不会因点击导致崩溃或静默异常。
4. `clipaste-release.entitlements` 内容与改动前完全一致（`git diff` 为空）。
5. Debug 与 Release 两种配置均能编译通过（`xcodebuild build`）。

## 风险与回退

- 风险低：本地存储路径是现有的、且是初始化失败时的既定回退路径。
- 若 Debug 仍签名失败，下一步排查 `DEVELOPMENT_TEAM` 是否已选个人 Team、Bundle ID 是否为 `com.long.ipaste`。
- 回退：本分支改动集中，`git checkout main` 即可还原。
