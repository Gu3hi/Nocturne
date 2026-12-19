---
name: 眠屿
description: iPhone 睡眠声景与渐强唤醒
colors:
  ink: "rgb(1.5% 2.1% 3.9%)"
  silver: "rgb(95% 95% 95%)"
  white: "#ffffff"
  black: "#000000"
  status: "rgb(68% 68% 68%)"
  apricot: "rgb(100% 79% 56%)"
  night: "rgb(72% 78% 100%)"
  dawn: "rgb(100% 78% 50%)"
typography:
  scene:
    fontFamily: "system-ui"
    fontWeight: 500
    letterSpacing: "2pt"
  time:
    fontFamily: "system-ui"
    fontWeight: 300
  heading:
    fontFamily: "system-ui"
    letterSpacing: "2pt"
spacing:
  dots: "8pt"
  header: "19pt"
  wake: "28pt"
  controls: "39pt"
  compact-controls: "28pt"
components:
  play:
    backgroundColor: "{colors.silver}"
    textColor: "{colors.black}"
    size: "88pt"
  play-compact:
    backgroundColor: "{colors.silver}"
    textColor: "{colors.black}"
    size: "76pt"
  scene-switch:
    textColor: "{colors.white}"
    size: "48pt"
  position-dot:
    size: "5pt"
  wake-row:
    padding: "18pt 0"
    textColor: "{colors.white}"
  mixer-slider:
    textColor: "{colors.white}"
  wake-slider:
    textColor: "{colors.apricot}"
---

# 眠屿设计规范

## Overview

**Creative North Star: "夜空图谱"**

墨色底上，月面的明暗由细密的点刻纹理构成。银色轨道从月后绕到月前，四芒星点出远近。音乐渐强时，暖光从月面向外扩散，控件保持原位。

夜里最容易找到的是银白色播放键。需要调节声音或时间时，原生表单承接细节，返回后仍能从一行文字读出唤醒状态。

**Key Characteristics:**
- 点刻月面和细线轨道
- 随音乐渐强变暖的星光
- 位置固定的播放键和可读的状态文字

## Colors

- **晨杏**（apricot）用于已启用的日出图标和唤醒表单。混音表单沿用白色。系统橙标示错误、混音静音警告和已激活的音频输出。
- **星光蓝与晨光金**（night、dawn）是星点和光晕的两个端点。月面另叠系统橙，最高不透明度为 53%。
- **墨黑、银白与灰**（ink、silver、status）分别用于全屏底、播放键底和唤醒说明。主文字与切换图标用白，播放键内图标用黑。

**The Dawn Rule.** 晨杏表示唤醒设置，月面变暖表示渐强进度。实际播放状态同时用文字说明。

## Typography

字号由 SwiftUI 动态字体决定。声景名用 `.title.weight(.medium)`，页头用 `.headline`，两者字距均为 2 pt。唤醒行标题用 `.headline`，说明用 `.subheadline`。常规布局中的时间用轻字重 `.title`。时间和滑杆百分比使用等宽数字，混音百分比用 `.caption`。

## Layout

播放器单列居中，内容超高时纵向滚动。页头两侧留 19 pt，唤醒行两侧留 28 pt。可用高度低于 700 pt 时，星空高度从 49% 调整为 42.5%（最低 211 pt），播放键从 88 pt 缩至 76 pt，按键间距从 39 pt 缩至 28 pt。辅助功能字号下，已启用的起床时间另起一行。

## Elevation & Depth

播放器没有自定义投影。径向光晕在月后，轨道分前后两次绘制。弹层由系统处理遮罩、表单分组与材质。

## Shapes

圆形用于月面、主键和位置点。三条扁椭圆轨道中间一条为点线。原生表单沿用系统圆角，唤醒入口用上方分隔线划出整行热区。

## Components

- **星空与声景**。横滑星空或点两侧按钮循环切换，声景名以 0.35 秒淡入淡出。四个位置点以 95% 与 28% 白色区分当前项与其余项。
- **播放控制**。未播放时显示播放，夜间播放时显示暂停，进入晨醒后显示停止。切换键保留 48 pt 热区，图标按钮提供读屏标签。
- **渐强唤醒**。整行打开表单，滚轮选择起床时间，滑杆显示应用内音量。试听持续 20 秒，修改草稿会停止试听，保存才应用设置。
- **混音**。半高或全高面板内，四个声部即时生效，按声景分别保存。全部归零时停止播放和唤醒，显示警告并禁用试听。

## Do's and Don'ts

- **Do** 保留横滑和按钮两种切换方式。
- **Do** 在开启“减弱动态效果”时停用星空循环动画，保留文字反馈。
- **Don't** 把“播放后开启”写成“已开启”。
- **Don't** 用系统闹铃图标或响铃文案表示音乐渐强。

## 1.1 入睡引导
入睡引导位于声景名和播放键之间。未播放时可以试听两分钟，播放时显示放松、舒缓或静夜，这些名称描述声音。星轨速度独立缓动，以连续相位衔接心率和睡眠记录变化。手表端优先显示连接状态、带时间的心率和最近睡眠记录。没有新样本时不显示推算心率。
