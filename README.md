# refined-ui-skills

这里收的是做过、而且打磨到满意的界面特效和 UI 设计，按门类分好。每一个都拆成独立模块，附一份写给 AI 编程助手（Claude Code 等）看的 `SKILL.md`。在别的 iOS / macOS 项目里，可以直接让助手照着接进去。

A curated collection of refined, reusable UI effects and design patterns, grouped by category. Each one is packaged as an agent skill (`SKILL.md` plus drop-in source) for SwiftUI on iOS and macOS.

## 门类 Categories

### silky：丝滑的过渡和动效

柔和、连贯，不突兀。

| Skill | 是什么 | 平台 |
|---|---|---|
| [frost-shockwave](skills/silky/frost-shockwave/) | 点一下，从手指处荡开一团柔软的雾，扫过的地方露出新页面，最后屏幕四周的光晕闪一下 | SwiftUI + Metal，iOS 17+ / macOS 14+ |

以后的门类（例如配色、布局、反馈、加载）各占一个文件夹：`skills/<门类>/<skill>/`。

## 怎么用

**让 Claude Code 自动发现（推荐）**：把想要的 skill 文件夹拷进 `~/.claude/skills/`：

```bash
git clone https://github.com/hou-physics/refined-ui-skills.git
cp -R refined-ui-skills/skills/silky/frost-shockwave ~/.claude/skills/
```

之后在任何项目里都可以说："用 frost-shockwave 这个 skill，给 XX 按钮加上打开时的冲击波效果"。

**不安装**：直接告诉助手"读 `<路径>/skills/silky/frost-shockwave/SKILL.md`，照它接到 XX 上"。

**手动**：每个 skill 的 `Sources/` 里是能直接拖进 Xcode 的源文件，`SKILL.md` 里写了接入步骤、调参表和踩过的坑。

## 结构

```
skills/<门类>/<skill>/
  SKILL.md      # 说明：何时用、接入步骤、参数、踩过的坑、验收方法
  Sources/      # 能直接拷进项目的代码
```

## License

MIT
