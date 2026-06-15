# Firework

DOS 汇编烟花动画（VGA mode 13h，320×200×256 色）。  
全部逻辑在单个源文件 `firework.asm` 中，使用 MASM 5.x 编写。

## 效果

- 火箭从屏幕底部升空，约 2 秒后在上方爆炸
- 六色主题轮换：金 → 绿 → 红 → 蓝 → 紫 → 青
- 约 220 个爆炸粒子，尺寸随机为 1×1、2×2、3×3
- 升空音效 + 爆炸后《超级马里奥兄弟》过关曲风格 fanfare
- 简单物理：重力、阻力、固定点运算

## 环境

- **MASM 5.x** + **LINK**
- 支持 **VGA 图形模式 13h** 的 DOS 环境（推荐 [DOSBox](https://www.dosbox.com/)）
- PC 扬声器（音效）

## 编译与运行

```bat
masm firework.asm;
link firework.obj;
firework.exe
```

在 DOSBox 中先将项目目录挂载为盘符，再执行上述命令即可。

## 操作

| 按键 | 功能 |
|------|------|
| `Esc` | 退出程序，恢复文本模式 |

程序会自动循环发射烟花，无需额外按键。

## 源码结构

所有子程序均在 `firework.asm` 内以 `PROC` / `ENDP` 定义，链接后生成一个 `firework.exe`。主要模块包括：

- `InitVGA` / `InitPalette` / `InitThemePalette` — 图形与调色板
- `LaunchRocket` / `UpdateRocketAscent` — 火箭升空
- `TriggerBurst` / `SpawnPyBurst` — 爆炸与粒子生成
- `UpdateBurstPart` / `DrawParticles` — 粒子运动与绘制
- `UpdateSound` — 升空与过关音效

## 说明

本程序依赖 BIOS（`INT 10h` 设显模式、`INT 15h` 延时、`INT 16h` 读键）及 VGA 显存 `0A000h`，在 emu8086 或 Proteus 8086 实验板上通常无法完整运行。
