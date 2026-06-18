# Debug 本地化运行 + iCloud 同步开关 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 让免费 Apple ID 能在本机以 Debug 构建签名运行 iPaste，同时把 iCloud 同步保留为默认关闭、Release 版可用的开关。

**Architecture:** 利用工程现有的 Debug/Release 两套 entitlements——Debug 去掉 iCloud/推送能力（免费账号可签名），Release 保留（付费账号打包可用）。新增编译期标志 `isCloudSyncAvailable`（`#if DEBUG` → false）作为「本构建是否支持同步」的唯一事实来源，用于在 Debug 版禁用同步开关并兜底拦截开启请求。同步业务代码不删。

**Tech Stack:** Swift / SwiftUI / SwiftData / Xcode 26.2，macOS app target `iPaste`，无单元测试 target——验证通过 `xcodebuild build`（Debug + Release）+ 手动运行。

**测试说明:** 本次改动集中在 entitlements（签名配置）与 SwiftUI 设置界面，无法用 XCTest 单元测试覆盖。每个任务的验证方式是「编译通过 + 指定的可观察结果」，最终任务做 Debug/Release 双配置编译校验。

---

### Task 1: 去掉 Debug entitlements 的 iCloud / 推送能力

**Files:**
- Modify: `clipaste/clipaste.entitlements`

- [ ] **Step 1: 编辑 Debug entitlements**

把文件整体替换为下面内容（删除 `aps-environment`、`icloud-container-identifiers`、`icloud-services` 三项，保留 Sparkle 的 `mach-lookup` 项）：

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>com.apple.security.temporary-exception.mach-lookup.global-name</key>
	<array>
		<string>$(PRODUCT_BUNDLE_IDENTIFIER)-spki</string>
		<string>$(PRODUCT_BUNDLE_IDENTIFIER)-spks</string>
	</array>
</dict>
</plist>
```

- [ ] **Step 2: 确认 Release entitlements 未被改动**

Run: `git diff --stat clipaste/clipaste-release.entitlements`
Expected: 无输出（该文件零改动）。

- [ ] **Step 3: 校验 Debug 能编译（关闭签名以隔离证书因素）**

Run:
```bash
cd /Users/long/learn/iPaste
xcodebuild -project iPaste.xcodeproj -scheme iPaste -configuration Debug \
  -destination 'platform=macOS' \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
  build 2>&1 | tail -5
```
Expected: 末尾出现 `** BUILD SUCCEEDED **`

- [ ] **Step 4: Commit**

```bash
cd /Users/long/learn/iPaste
git add clipaste/clipaste.entitlements
git commit -m "build: Debug entitlements 去除 iCloud/推送能力以支持免费账号签名"
```

---

### Task 2: 新增编译期能力标志 `isCloudSyncAvailable`

**Files:**
- Modify: `clipaste/Managers/ClipboardModelContainerFactory.swift:24-29`

- [ ] **Step 1: 在 factory 类中新增静态能力标志**

在 `ClipboardModelContainerFactory` 类里、`cloudKitContainerIdentifier` 定义之后、`private init()` 之前，插入：

```swift
    /// 当前构建是否具备 iCloud 同步能力。
    /// Debug 构建的 entitlements 不含 iCloud（供免费账号本机签名），故关闭；
    /// Release 构建 entitlements 含 iCloud，开启。
    static var isCloudSyncAvailable: Bool {
        #if DEBUG
        return false
        #else
        return true
        #endif
    }
```

修改后该段应为：

```swift
final class ClipboardModelContainerFactory: @unchecked Sendable {
    static let shared = ClipboardModelContainerFactory()
    // 仅用于 CloudKit preflight / 诊断；是否启用同步由用户设置决定。
    static let cloudKitContainerIdentifier = "iCloud.com.long.ipaste"

    /// 当前构建是否具备 iCloud 同步能力。
    /// Debug 构建的 entitlements 不含 iCloud（供免费账号本机签名），故关闭；
    /// Release 构建 entitlements 含 iCloud，开启。
    static var isCloudSyncAvailable: Bool {
        #if DEBUG
        return false
        #else
        return true
        #endif
    }

    private init() {}
```

- [ ] **Step 2: 校验编译通过**

Run:
```bash
cd /Users/long/learn/iPaste
xcodebuild -project iPaste.xcodeproj -scheme iPaste -configuration Debug \
  -destination 'platform=macOS' \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
  build 2>&1 | tail -5
```
Expected: `** BUILD SUCCEEDED **`

- [ ] **Step 3: Commit**

```bash
cd /Users/long/learn/iPaste
git add clipaste/Managers/ClipboardModelContainerFactory.swift
git commit -m "feat: 新增 isCloudSyncAvailable 编译期能力标志"
```

---

### Task 3: 在 `setSyncEnabled` 中兜底拦截不可用时的开启请求

**Files:**
- Modify: `clipaste/Managers/ClipboardRuntimeStore.swift:177`

- [ ] **Step 1: 在 `setSyncEnabled` 方法开头加守卫**

把方法开头：

```swift
    func setSyncEnabled(_ enabled: Bool) {
        guard enabled != isSyncEnabled else {
```

改为：

```swift
    func setSyncEnabled(_ enabled: Bool) {
        guard ClipboardModelContainerFactory.isCloudSyncAvailable || !enabled else {
            appendDiagnostic(level: .warning, message: "当前构建不支持 iCloud 同步，已忽略开启请求")
            return
        }

        guard enabled != isSyncEnabled else {
```

（其余方法体不变。）

- [ ] **Step 2: 校验编译通过**

Run:
```bash
cd /Users/long/learn/iPaste
xcodebuild -project iPaste.xcodeproj -scheme iPaste -configuration Debug \
  -destination 'platform=macOS' \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
  build 2>&1 | tail -5
```
Expected: `** BUILD SUCCEEDED **`

- [ ] **Step 3: Commit**

```bash
cd /Users/long/learn/iPaste
git add clipaste/Managers/ClipboardRuntimeStore.swift
git commit -m "feat: 同步不可用的构建中拦截开启请求"
```

---

### Task 4: 设置界面——同步不可用时禁用开关并显示说明

**Files:**
- Modify: `clipaste/Views/AdvancedSettingsView.swift:96-106`

- [ ] **Step 1: 替换 `dataSyncSection` 中的 Toggle**

把当前的 Toggle（`AdvancedSettingsView.swift:98-106`）：

```swift
            Toggle(isOn: syncEnabledBinding) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Sync via iCloud")
                    Text("Seamlessly sync clipboard history across all Macs signed in with the same Apple ID.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .disabled(runtimeStore.isSyncing)
```

替换为：

```swift
            Toggle(isOn: syncEnabledBinding) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Sync via iCloud")
                    if ClipboardModelContainerFactory.isCloudSyncAvailable {
                        Text("Seamlessly sync clipboard history across all Macs signed in with the same Apple ID.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("iCloud sync is unavailable in this development build. It will be available in signed Release builds.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .disabled(runtimeStore.isSyncing || !ClipboardModelContainerFactory.isCloudSyncAvailable)
```

说明：`runtimeStore.isSyncEnabled` 在 Debug 默认为 false，故其下方的状态指示与诊断面板（`:108-146`）不会显示；无需改动那一段。

- [ ] **Step 2: 校验编译通过**

Run:
```bash
cd /Users/long/learn/iPaste
xcodebuild -project iPaste.xcodeproj -scheme iPaste -configuration Debug \
  -destination 'platform=macOS' \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
  build 2>&1 | tail -5
```
Expected: `** BUILD SUCCEEDED **`

- [ ] **Step 3: Commit**

```bash
cd /Users/long/learn/iPaste
git add clipaste/Views/AdvancedSettingsView.swift
git commit -m "feat: Debug 构建中将 iCloud 同步开关显示为禁用并附说明"
```

---

### Task 5: 双配置编译校验 + Release entitlements 完整性确认

**Files:** 无（仅校验）

- [ ] **Step 1: Debug 配置编译**

Run:
```bash
cd /Users/long/learn/iPaste
xcodebuild -project iPaste.xcodeproj -scheme iPaste -configuration Debug \
  -destination 'platform=macOS' \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
  build 2>&1 | tail -5
```
Expected: `** BUILD SUCCEEDED **`

- [ ] **Step 2: Release 配置编译（确认 Release 路径未被改坏）**

Run:
```bash
cd /Users/long/learn/iPaste
xcodebuild -project iPaste.xcodeproj -scheme iPaste -configuration Release \
  -destination 'platform=macOS' \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
  build 2>&1 | tail -5
```
Expected: `** BUILD SUCCEEDED **`

- [ ] **Step 3: 确认 Release entitlements 自始至终零改动**

Run:
```bash
cd /Users/long/learn/iPaste
git log --oneline -- clipaste/clipaste-release.entitlements | head -3
git diff main -- clipaste/clipaste-release.entitlements
```
Expected: 第二条命令无输出（相对 main 无差异）。

- [ ] **Step 4（手动，开发者执行）: 本机签名运行验收**

在 Xcode 中：选中工程 → Signing & Capabilities → Team 选个人 Apple ID → 确认 Bundle ID 为 `com.long.ipaste` → 选目标 My Mac → ⌘R。
Expected:
- 无 CloudKit / Push Notifications 的 provisioning 报错，App 启动。
- 首次启动按提示到「系统设置 → 隐私与安全性 → 辅助功能」勾选 iPaste。
- ⌘⇧C 唤出剪贴板面板，复制文本/图片后能被记录。
- 设置 → 高级 → "Data Sync"：开关为禁用态，副标题显示 "unavailable in this development build" 说明。
```

---

## 验收标准映射（对照设计文档）

1. 免费账号 Debug 可签名运行 → Task 1 + Task 5 Step 4
2. 默认本地存储、核心功能正常 → Task 5 Step 4
3. Debug 版同步开关禁用+说明 → Task 4 + Task 5 Step 4
4. Release entitlements 零改动 → Task 1 Step 2 + Task 5 Step 3
5. Debug/Release 均编译通过 → Task 5 Step 1-2
