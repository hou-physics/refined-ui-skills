---
name: frost-shockwave
description: SwiftUI + Metal "Frost Shockwave" tap-to-open transition for iOS 17+/macOS 14+ — a soft, wide, tilted-ellipse mist spreads from the tap point, barely bends the content it crosses, reveals the new screen underneath, leaves a fading tint, and ends with an Apple-Intelligence-style glow flashing once around the screen edge. Use when the user wants this shockwave / ripple / mist reveal effect, or a premium "summon the assistant" opening animation in a SwiftUI app.
---

# Frost Shockwave

点一下按钮（例如"问 Albert"），从手指处荡开一团柔软的雾：雾扫过的地方直接露出新页面，内容只被轻轻扭一下，雾过去后留一层淡色慢慢褪，最后屏幕四周的彩色光晕闪一下就没了。整个过程约 1.4 秒。

来源：海獭德语（OtterDeutsch）iOS 版里打开 AI 助手 Albert 的动画，2026-12 迭代到第四版定稿。

文件：
- `Sources/FrostShockwave.swift`：配色、参数和曲线（都是纯函数，可以写单测）、截屏、控制器 `FrostShockwave`、那一层 `frostShockwaveLayer`
- `Sources/FrostShockwave.metal`：全部效果都在一个 `layerEffect` 着色器里算

## 接进一个应用（4 步）

1. 把两个文件拷进 app target。`.metal` 要在 Compile Sources 里，Xcode 会自动编译。
2. 在最外层容器上持有控制器，把那一层挂在新页面**上面**：

```swift
@State private var fx = FrostShockwave(palette: .frost)
@State private var showAssistant = false

var body: some View {
    ZStack {
        MainContent()
        if showAssistant { AssistantPage(onClose: { showAssistant = false; fx.cancel() }) }
    }
    .frostShockwaveLayer(fx)          // 一定写在页面之后：这一层要盖在新页面上面
}
```

3. 按钮记下手指位置（窗口坐标），点下时发波：

```swift
@Environment(\.accessibilityReduceMotion) private var reduceMotion
@State private var center: CGPoint = .zero

Button("问 Albert") {
    fx.fire(from: center, reduceMotion: reduceMotion) { showAssistant = true }
}
.onGeometryChange(for: CGPoint.self) { p in
    let f = p.frame(in: .global); return CGPoint(x: f.midX, y: f.midY)
} action: { center = $0 }
```

4. 想换颜色：`FrostShockwave(palette: .halo)` 或 `.aurora`，也可以自己写一个 `FrostShockwavePalette(outer:mid:inner:pale:)`。

`fire` 做的事：先拍当前屏幕，**立刻**不带动画地打开新页面，再把快照盖在上面放波，波放完自己撤掉。这一层不挡点按，新页面一出来就能点、能打字。

## 为什么这样做（踩过的坑，别再走回去）

| 试过的做法 | 问题 | 现在的做法 |
|---|---|---|
| 四道分开的彩色圆环 | "一下出了四个波纹，很奇怪" | 只要**一道**又宽又柔的高斯光带（σ≈95 点），颜色在带子里渐变 |
| 先铺一层纯色底，再淡入新页面 | 中间有一段**全黑或全白**的空屏，感觉很差 | 新页面一开始就在底下，快照被扫开后**直接露出**新页面 |
| 新页面在波开始的同一刻打开 | 露出来的地方有一瞬是空的，内容还没画出来 | 等 `lead = 0.15` 秒再开始扫，先让底下的页面画好 |
| 透镜偏移 8 点、色散 2.6 点 | 扭曲太夸张 | 透镜 2.5 点、色散 0.8 点："有一点点扭曲，但很少" |
| σ 30–38 点的窄光带 | 波包"挤得太紧" | σ 95 点，透镜那一圈 90 点宽：像雾一样弥散 |
| 1 − e^(−3t) 的曲线 | 推得太慢 | k = 4.5：雾差不多一下子就漫满 |
| 直接用 SwiftUI 视图做扭曲 | UIKit 托管的滚动视图、输入框进不了着色器 | 先拍一张窗口快照，再对快照做 `layerEffect` |
| 正圆 | 显得呆板 | 压扁、微斜的椭圆（竖/横 = 0.55，转 −12°），像一圈平躺的环 |

另外几条：
- 深色外观用"加光"（screen 叠加），浅色外观用"淡染"。如果浅色也用加光，整屏会发白。
- 快照最多拍到 2 倍分辨率；3 倍拍得慢，着色器取样也慢。
- 打开了"减弱动态效果"，或者拍不到屏幕时，就不放波，改成普通淡入。

## 调参（都在 `FrostShockwaveMath`）

| 参数 | 默认 | 调大会怎样 |
|---|---|---|
| `duration` | 0.9 s | 波走得更慢（收尾光晕跟着一起延后） |
| `k` | 4.5 | 更"冲"：前面更快、后面更平 |
| `bandWidth` | 95 | 更弥散、更像雾 |
| `maxRefraction` / `maxChroma` | 2.5 / 0.8 | 扭曲、色散更明显（不建议超过 4 / 1.5） |
| `aspect` / `angle` | 0.55 / −12° | 椭圆更圆 / 倾斜方向不同 |
| `washPeak` | 0.28 | 雾过去后留下的颜色更浓 |
| `edgeStart / edgePeak / edgeEnd` | 0.55 / 0.8 / 1.35 | 收尾光晕出现、最亮、消失的时间（按 q 算） |
| `cornerRadius` | 55 | 光晕的圆角：iPhone 约 55，Mac 窗口约 10–12 |
| `lead` | 0.15 s | 新页面更复杂、画得更慢时调大 |

q = 点下后过了多久 ÷ duration，可以超过 1（收尾光晕就在 q > 1 之后）。

## macOS

同一套代码就能用（macOS 14+）。快照用的是 `NSView.cacheDisplay`，拍的是 key window 的 contentView。`cornerRadius` 改成窗口的圆角（约 10）。

## 验收怎么做

只用单测验收，看不出动画好不好，一定要录屏看。
1. 先把 `duration` 临时改成 2.7（放慢 3 倍），在模拟器里录屏：`xcrun simctl io <udid> recordVideo --codec=h264 out.mp4`，然后点按钮。
2. 抽帧看（例如用 `AVAssetImageGenerator` 每 0.05 秒取一帧）。确认这几点：
   - 从头到尾没有任何一帧是全黑或全白的空屏；
   - 雾是一整团，不是几道分开的圈；
   - 内容只是轻轻弯一下；
   - 最后屏幕四周的光晕亮一下就消失。
3. 深色、浅色外观各录一遍。
4. 改回 0.9 再交付。

建议写的单测：曲线两头是 0 和 1；椭圆距离在长轴、短轴方向是对的；露出圈扫完时盖住最远的角；收尾光晕从 0 起、到 1、再回 0，中间没有跳变。
