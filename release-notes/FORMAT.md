# Release Note 格式规范

本目录保存每个版本的 release note 正文（`vX.Y.Z.md`），与 GitHub Release 上发布的内容**逐字一致**。
修改流程：改本目录的文件 → 用 `gh release edit` 同步到 GitHub。

---

## 1. 标题

- Release 标题就是 tag：`v1.1.1`
- 正文第一行是同样的一级标题：`## v1.1.1`

不要写副标题、不要在标题里塞摘要——摘要属于 Highlights。

---

## 2. 正文结构

```markdown
## vX.Y.Z

[发行版本对照表 —— 仅当本版有两个发行包时出现，不加小标题]

### Highlights

一到两段，说清"这版解决什么问题、为什么"

----

### 新增 | New
* ...

### 改进 | Improved
* ...

### 修复 | Fix
* ...

### 文档 | Docs
* ...

**Full Changelog**: [vA -> vB](compare 链接)
```

规则：

| 项 | 规定 |
|---|---|
| 分隔线 | `----`（四个连字符），位于 Highlights 与变更清单之间 |
| 章节 | `新增 \| New`、`改进 \| Improved`、`修复 \| Fix`、`文档 \| Docs`，需要时再加 `持续集成 \| CI`；**空的章节不要留** |
| 顺序 | 新增 → 改进 → 修复 → 文档 → CI |
| 章节标题 | 中文在前、英文在后，中间用 ` \| ` 分隔（前后各一个空格） |

---

## 3. 发行版本对照表

**只在"同一版本有两个安装包"时出现**，紧跟在 `## vX.Y.Z` 之后，**不加小标题**。

列固定为四行，不再增删：

```markdown
| | **VBS 方案** | **Headless 方案** |
|---|---|---|
| 发行包 | `…-vbs.zip` | `…-conhost.zip` |
| 启动方式 | `wscript.exe` + VBS 壳 | `conhost.exe --headless` |
| 系统要求 | Windows 10 / 11 | **Windows 11 22H2（build 22621）+** |
| 任务状态 | 启动后立刻 `0x0`（wscript 秒退） | 长期 `0x41301`（运行中，可监控） |
```

- 表头统一叫 **VBS 方案** / **Headless 方案**，不用「方案 A / 方案 B」
- 只有单一安装包的版本（如 v1.0.0）**不出现这张表**

---

## 4. 条目写法

```markdown
* 描述 ([短 hash](https://github.com/EastMG/pixpin-gamepad-screenshot-bridge/commit/<全 hash>)) @EastMG
```

- 一条一事；不要写"优化若干问题""体验提升"这类无法验证的话
- **修复类**写清三段：什么现象 → 原因 → 现在怎样
- 术语与 README 保持一致（VBS 方案 / Headless 方案 / Share 键 / QuickSave / Copy）
- 不写内部吐槽、不写未验证的内容、不写"应该""大概"这类不确定表述
- 每条末尾必须有 `@作者`

---

## 5. Full Changelog

| 情况 | 写法 |
|---|---|
| 有上一个版本 | `**Full Changelog**: [v1.0.0 -> v1.1.0](https://github.com/EastMG/pixpin-gamepad-screenshot-bridge/compare/v1.0.0...v1.1.0)` |
| 首个版本 | `**Full Changelog**: 首个版本` |

---

## 6. 发布

```powershell
# 新版本
gh release create vX.Y.Z <assets...> --title "vX.Y.Z" --notes-file release-notes/vX.Y.Z.md

# 修订已有版本
gh release edit vX.Y.Z --title "vX.Y.Z" --notes-file release-notes/vX.Y.Z.md
```

改完务必回读一次，确认渲染正常：

```powershell
gh release view vX.Y.Z --json body --jq .body
```
