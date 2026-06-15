; ============================================================================
; 单发烟花动画 - VGA 模式 13h（320×200×256 色），MASM 5.x
; 依赖：DOS + VGA 显存 0A000h + PC BIOS（INT 10h/15h/16h）
; 操作：Esc 退出；烟花自动循环发射
; ============================================================================

.MODEL SMALL
.STACK 400H

; ---------- 屏幕与粒子容量 ----------
SCREEN_W     EQU 320          ; 屏幕宽度（像素）
SCREEN_H     EQU 200          ; 屏幕高度（像素）
MAX_PART     EQU 112          ; 粒子槽总数（0=火箭，1..N=爆炸粒子）
PY_PART_CNT  EQU 110          ; 每次爆炸生成的粒子数

; ---------- 爆炸粒子物理（定点数） ----------
GRAVITY_FP   EQU 30           ; 重力加速度（8.8 定点，每帧加到 vy）
PY_SPEED_MUL EQU 50H          ; 方向向量 × 此系数得初速度
SPD_SCALE_MIN EQU 2           ; 速度缩放随机下限
SPD_SCALE_RNG EQU 30          ; 速度缩放随机范围
SPD_SCALE_DIV EQU 4           ; 速度缩放除数（右移位数）

; ---------- 主题配色 ----------
THEME_COUNT    EQU 6          ; 主题数：金/绿/红/蓝/紫/青
THEME_MAX_COLORS EQU 9        ; 每主题最多调色板条目数
LIFE_MIN     EQU 40           ; 粒子最短寿命（帧）
LIFE_RNG     EQU 31           ; 粒子寿命随机附加帧数
GOLD_COLOR   EQU 44           ; 金色调色板索引

; ---------- 火箭尾迹 ----------
TRAIL_MAX    EQU 18           ; 尾迹最大长度（像素行）
TRAIL_MIN    EQU 1            ; 尾迹最小长度

; ---------- 粒子状态标志 ----------
PART_BURST   EQU 3            ; PartActive=3 表示爆炸散射粒子

; ---------- 火箭升空参数 ----------
ROCKET_START_Y  EQU SCREEN_H - 8   ; 火箭起始 Y（近屏幕底部）
; v0=-900, a=+14 → 约 65 帧后速度归零，上升约 115px，顶点 y≈77
ROCKET_V0_FP    EQU 0FC7CH      ; 初速度（8.8 定点，负值=向上）
ROCKET_ACCEL_FP EQU 14          ; 加速度（模拟重力减速上升）
; 约 65 帧 × 33ms ≈ 2.1 秒到达顶点并爆炸
ASCENT_USEC_H   EQU 0           ; 升空帧 BIOS 延时（微秒，高字）
ASCENT_USEC_L   EQU 2EE0H       ; 升空帧 BIOS 延时（微秒，低字 ≈12000μs）
FRAME_CPU_LOOP  EQU 400H        ; 每帧额外空循环次数（调节 CPU 占用）

; ---------- 爆炸阶段帧率 ----------
BURST_USEC_H     EQU 0          ; 爆炸阶段帧延时（高字）
BURST_USEC_L     EQU 04D19H     ; 爆炸阶段帧延时（低字）
BURST_DELAY      EQU 0400H      ; 空闲等待循环次数

.DATA
    ; ---------- 全局状态 ----------
    RandSeed     DW 0           ; 伪随机数种子（INT 1Ah 时钟初始化）
    ExitFlag     DB 0           ; 1=用户按 Esc，主循环退出
    RelaunchDly  DB 0           ; 全部粒子消失后的重发等待帧数
    RocketPosFp  DW 0           ; 火箭位置（8.8 定点）
    RocketVelFp  DW 0           ; 火箭速度（8.8 定点）
    BurstHold    DB 0           ; 爆炸后帧延时计数（DrawParticles/ShortDelay）
    BurstX       DW 0           ; 爆炸中心 X
    BurstY       DW 0           ; 爆炸中心 Y
    BurstFired     DB 0         ; 1=本发烟花已爆炸
    ThemeIdx       DB 0         ; 下一发使用的主题索引
    BurstTheme     DB 0         ; 当前爆炸使用的主题索引

    ; ---------- 六色主题：每主题颜色数 / 火箭色 / 调色板索引表 ----------
    ThemeColorCntTab DB 9,5,5,5,5,5
    ThemeRocketTab   DB 44,201,220,230,240,190   ; 金/绿/红/蓝/紫/青
    ThemeColors      DB 44,45,46,47,249,250,251,252,253
                     DB 201,206,210,211,212,0,0,0,0
                     DB 220,221,222,223,224,0,0,0,0
                     DB 230,231,232,233,234,0,0,0,0
                     DB 240,241,242,243,244,0,0,0,0
                     DB 190,191,192,193,194,0,0,0,0

    ; ---------- 爆炸散射方向表（110 个预计算方向，近似单位圆均匀采样） ----------
    ; 与 PY_PART_CNT 一一对应：第 i 个粒子用 PyDirVX[i], PyDirVY[i]
    ; 分量范围约 -6..+6，在 SPBAddOne 中 × PY_SPEED_MUL(80) 再随机缩放
    PyDirVX      DB 6,6,6,6,5,5,5,4,4,3,2
                 DB 2,1,1,0,0FFH,0FEH,0FEH,0FDH,0FDH,0FCH,0FCH
                 DB 0FBH,0FBH,0FAH,0FAH,0FAH,0FAH,0FAH,0FAH,0FAH,0FAH,0FBH
                 DB 0FBH,0FCH,0FCH,0FDH,0FDH,0FEH,0FEH,0FFH,0,1,1
                 DB 2,2,3,4,4,5,5,5,6,6,6
                 DB 6,6,6,6,5,5,5,4,4,3,2
                 DB 2,1,1,0,0FFH,0FEH,0FEH,0FDH,0FDH,0FCH,0FCH
                 DB 0FBH,0FBH,0FAH,0FAH,0FAH,0FAH,0FAH,0FAH,0FAH,0FAH,0FBH
                 DB 0FBH,0FCH,0FCH,0FDH,0FDH,0FEH,0FEH,0FFH,0,1,1
                 DB 2,2,3,4,4,5,5,5,6,6,6
    PyDirVY      DB 0,1,1,2,3,3,4,4,5,5,5
                 DB 6,6,6,6,6,6,6,5,5,5,4
                 DB 4,3,2,2,1,0,0,0FFH,0FEH,0FEH,0FDH
                 DB 0FCH,0FCH,0FBH,0FBH,0FBH,0FAH,0FAH,0FAH,0FAH,0FAH,0FAH
                 DB 0FAH,0FBH,0FBH,0FBH,0FCH,0FCH,0FDH,0FDH,0FEH,0FFH,0FFH
                 DB 0,1,1,2,3,3,4,4,5,5,5
                 DB 6,6,6,6,6,6,6,5,5,5,4
                 DB 4,3,2,2,1,0,0,0FFH,0FEH,0FEH,0FDH
                 DB 0FCH,0FCH,0FBH,0FBH,0FBH,0FAH,0FAH,0FAH,0FAH,0FAH,0FAH
                 DB 0FAH,0FBH,0FBH,0FBH,0FCH,0FCH,0FDH,0FDH,0FEH,0FFH,0FFH

    ; ---------- 粒子数组（槽 0=火箭，1..MAX_PART-1=爆炸粒子） ----------
    ; 访问约定：字节数组 PartColor/PartLife/PartActive/PartSize 用 [SI]
    ;           字数组 PartX/PartY/PartXFp 等用 [SI]，SI 须先 SHL 1
    PartX        DW MAX_PART DUP(0)    ; 整数像素 X（屏幕列）
    PartY        DW MAX_PART DUP(0)    ; 整数像素 Y（屏幕行，向下为正）
    PartXFp      DW MAX_PART DUP(0)    ; 亚像素 X 累加器（8.8 定点小数）
    PartYFp      DW MAX_PART DUP(0)    ; 亚像素 Y 累加器
    PartVelXFp   DW MAX_PART DUP(0)    ; X 速度（8.8 定点，散射时恒定）
    PartVelYFp   DW MAX_PART DUP(0)    ; Y 速度（8.8 定点，每帧 +GRAVITY_FP）
    PartColor    DB MAX_PART DUP(0)    ; VGA 调色板索引
    PartSize     DB MAX_PART DUP(2)    ; 绘制尺寸：1=单点，2=2×2，3=3×3
    PartLife     DB MAX_PART DUP(0)    ; 剩余寿命（帧），每帧减 1，0=消亡
    PartActive   DB MAX_PART DUP(0)    ; 0=空闲，1=火箭，3(PART_BURST)=散射

.CODE

; ----------------------------------------------------------------------------
; MAIN - 程序入口
;
; 初始化：VGA 13h → 调色板 → 发射第一发
; 主循环每帧顺序：
;   UpdateParticles → ClearScreen → DrawParticles → CheckRelaunch → ShortDelay
; Esc 退出时恢复文本模式 03h 并 INT 21h 4C00h 返回 DOS
; ----------------------------------------------------------------------------
MAIN PROC
        MOV     AX, @DATA
        MOV     DS, AX

        ; 用 BIOS 时钟（INT 1Ah）初始化随机种子
        MOV     AH, 00H
        INT     1AH
        MOV     RandSeed, DX

        CALL    InitVGA           ; 切换 VGA 320×200×256
        CALL    InitPalette       ; 默认调色板（全黑底）
        CALL    InitThemePalette  ; 写入六色主题调色板
        CALL    LaunchRocket      ; 发射第一发烟花

MainLoop:
        CALL    CheckEsc          ; 检测 Esc
        CMP     ExitFlag, 1
        JNE     MainWork
        MOV     AX, 0003H         ; 恢复 80×25 文本模式
        INT     10H
        MOV     AX, 4C00H         ; DOS 退出
        INT     21H
        JMP     MainLoop
MainWork:
        CALL    UpdateParticles   ; 物理：火箭上升 / 散射运动 / 顶点爆炸
        CALL    ClearScreen       ; 全屏写 0（黑），下一过程重绘当前帧
        CALL    DrawParticles     ; 画火箭或爆炸粒子
        CALL    CheckRelaunch     ; 全部消失后计数 75 帧再发射
        CALL    ShortDelay        ; 按阶段调节帧间隔
        JMP     MainLoop
MAIN ENDP

; ----------------------------------------------------------------------------
; InitVGA - INT 10h 设置 VGA 模式 13h（320×200，256 色）
; ----------------------------------------------------------------------------
InitVGA PROC
        MOV     AX, 0013H
        INT     10H
        RET
InitVGA ENDP

; ----------------------------------------------------------------------------
; InitPalette - 将调色板 0 号设为黑色（ClearScreen 写 0 对应此色）
; ----------------------------------------------------------------------------
InitPalette PROC
        PUSH    AX
        PUSH    DX
        MOV     DX, 3C8H
        XOR     AX, AX
        OUT     DX, AL          ; 选槽位 0
        MOV     DX, 3C9H
        OUT     DX, AL          ; R=0
        OUT     DX, AL          ; G=0
        OUT     DX, AL          ; B=0
        POP     DX
        POP     AX
        RET
InitPalette ENDP

; ----------------------------------------------------------------------------
; SetPalEntry - 设置单个调色板条目
; 输入：AL=索引, BL=R, BH=G, CL=B（各 0..63）
; ----------------------------------------------------------------------------
SetPalEntry PROC
        PUSH    AX
        PUSH    BX
        PUSH    CX
        PUSH    DX
        MOV     AH, AL
        MOV     DX, 3C8H
        MOV     AL, AH
        OUT     DX, AL
        MOV     DX, 3C9H
        MOV     AL, BL
        OUT     DX, AL
        MOV     AL, BH
        OUT     DX, AL
        MOV     AL, CL
        OUT     DX, AL
        POP     DX
        POP     CX
        POP     BX
        POP     AX
        RET
SetPalEntry ENDP

; ----------------------------------------------------------------------------
; InitThemePalette - 为六色主题写入自定义 RGB（金/绿/红/蓝/紫/青各一组）
; 基础黑色由 InitPalette 提供
; ----------------------------------------------------------------------------
InitThemePalette PROC
        PUSH    AX
        PUSH    BX
        PUSH    CX
        MOV     AL, GOLD_COLOR
        MOV     BL, 63
        MOV     BH, 30
        MOV     CL, 0
        CALL    SetPalEntry
        MOV     AL, 45
        MOV     BL, 63
        MOV     BH, 42
        MOV     CL, 0
        CALL    SetPalEntry
        MOV     AL, 46
        MOV     BL, 63
        MOV     BH, 52
        MOV     CL, 4
        CALL    SetPalEntry
        MOV     AL, 47
        MOV     BL, 63
        MOV     BH, 60
        MOV     CL, 12
        CALL    SetPalEntry
        MOV     AL, 249
        MOV     BL, 45
        MOV     BH, 18
        MOV     CL, 2
        CALL    SetPalEntry
        MOV     AL, 250
        MOV     BL, 55
        MOV     BH, 25
        MOV     CL, 3
        CALL    SetPalEntry
        MOV     AL, 251
        MOV     BL, 63
        MOV     BH, 63
        MOV     CL, 28
        CALL    SetPalEntry
        MOV     AL, 252
        MOV     BL, 63
        MOV     BH, 63
        MOV     CL, 0
        CALL    SetPalEntry
        MOV     AL, 253
        MOV     BL, 63
        MOV     BH, 63
        MOV     CL, 50
        CALL    SetPalEntry
        MOV     AL, 201
        MOV     BL, 0
        MOV     BH, 63
        MOV     CL, 0
        CALL    SetPalEntry
        MOV     AL, 206
        MOV     BL, 28
        MOV     BH, 63
        MOV     CL, 0
        CALL    SetPalEntry
        MOV     AL, 210
        MOV     BL, 0
        MOV     BH, 63
        MOV     CL, 20
        CALL    SetPalEntry
        MOV     AL, 211
        MOV     BL, 0
        MOV     BH, 63
        MOV     CL, 10
        CALL    SetPalEntry
        MOV     AL, 212
        MOV     BL, 12
        MOV     BH, 63
        MOV     CL, 5
        CALL    SetPalEntry
        MOV     AL, 220
        MOV     BL, 63
        MOV     BH, 0
        MOV     CL, 0
        CALL    SetPalEntry
        MOV     AL, 221
        MOV     BL, 63
        MOV     BH, 15
        MOV     CL, 0
        CALL    SetPalEntry
        MOV     AL, 222
        MOV     BL, 63
        MOV     BH, 30
        MOV     CL, 5
        CALL    SetPalEntry
        MOV     AL, 223
        MOV     BL, 63
        MOV     BH, 45
        MOV     CL, 10
        CALL    SetPalEntry
        MOV     AL, 224
        MOV     BL, 63
        MOV     BH, 55
        MOV     CL, 20
        CALL    SetPalEntry
        MOV     AL, 230
        MOV     BL, 0
        MOV     BH, 10
        MOV     CL, 63
        CALL    SetPalEntry
        MOV     AL, 231
        MOV     BL, 5
        MOV     BH, 25
        MOV     CL, 63
        CALL    SetPalEntry
        MOV     AL, 232
        MOV     BL, 12
        MOV     BH, 35
        MOV     CL, 63
        CALL    SetPalEntry
        MOV     AL, 233
        MOV     BL, 20
        MOV     BH, 45
        MOV     CL, 63
        CALL    SetPalEntry
        MOV     AL, 234
        MOV     BL, 35
        MOV     BH, 55
        MOV     CL, 63
        CALL    SetPalEntry
        MOV     AL, 240
        MOV     BL, 45
        MOV     BH, 0
        MOV     CL, 63
        CALL    SetPalEntry
        MOV     AL, 241
        MOV     BL, 55
        MOV     BH, 10
        MOV     CL, 63
        CALL    SetPalEntry
        MOV     AL, 242
        MOV     BL, 63
        MOV     BH, 15
        MOV     CL, 63
        CALL    SetPalEntry
        MOV     AL, 243
        MOV     BL, 63
        MOV     BH, 30
        MOV     CL, 63
        CALL    SetPalEntry
        MOV     AL, 244
        MOV     BL, 63
        MOV     BH, 45
        MOV     CL, 63
        CALL    SetPalEntry
        MOV     AL, 190
        MOV     BL, 0
        MOV     BH, 63
        MOV     CL, 63
        CALL    SetPalEntry
        MOV     AL, 191
        MOV     BL, 0
        MOV     BH, 55
        MOV     CL, 55
        CALL    SetPalEntry
        MOV     AL, 192
        MOV     BL, 5
        MOV     BH, 63
        MOV     CL, 50
        CALL    SetPalEntry
        MOV     AL, 193
        MOV     BL, 15
        MOV     BH, 63
        MOV     CL, 45
        CALL    SetPalEntry
        MOV     AL, 194
        MOV     BL, 25
        MOV     BH, 63
        MOV     CL, 40
        CALL    SetPalEntry
        POP     CX
        POP     BX
        POP     AX
        RET
InitThemePalette ENDP

; ----------------------------------------------------------------------------
; ClearScreen - 清空 VGA 显存 0A000h（64000 字节全写 0）
; ----------------------------------------------------------------------------
ClearScreen PROC
        PUSH    AX
        PUSH    CX
        PUSH    DI
        PUSH    ES
        MOV     AX, 0A000H
        MOV     ES, AX
        MOV     CX, 64000
        XOR     AX, AX
        XOR     DI, DI
        REP     STOSB
        POP     ES
        POP     DI
        POP     CX
        POP     AX
        RET
ClearScreen ENDP

; ----------------------------------------------------------------------------
; PutPixel - 在 VGA 显存绘制单像素
; 输入：BX=y, CX=x, AL=调色板颜色索引；坐标越界则直接返回
;
; 显存布局（模式 13h，320×200，每像素 1 字节）：
;   字节偏移 offset = y × SCREEN_W + x = y × 320 + x
;   线性寻址，无行尾填充（pitch = 320）
;   物理地址 = 段 0A000h : 偏移 offset  →  代码中 ES=0A000h, DI=offset
;
; 实现步骤：
;   1. 边界检查：0 ≤ x < 320，0 ≤ y < 200
;   2. DI = y；DI × 320；DI += x
;   3. ES:[DI] = AL（写入调色板索引，非 RGB）
; ----------------------------------------------------------------------------
PutPixel PROC
        PUSH    DX
        PUSH    DI
        PUSH    ES
        CMP     CX, 0
        JL      PPExit
        CMP     BX, 0
        JL      PPExit
        CMP     CX, SCREEN_W
        JAE     PPExit
        CMP     BX, SCREEN_H
        JAE     PPExit
        PUSH    AX
        MOV     AX, BX
        MOV     DX, 320
        MUL     DX
        ADD     AX, CX
        MOV     DI, AX
        POP     AX
        PUSH    AX
        MOV     AX, 0A000H
        MOV     ES, AX
        POP     AX
        MOV     ES:[DI], AL
PPExit:
        POP     ES
        POP     DI
        POP     DX
        RET
PutPixel ENDP

; ----------------------------------------------------------------------------
; GetRocketTrailLen - 根据火箭当前速度估算尾迹长度
; 输出：AL = 尾迹行数（TRAIL_MIN .. TRAIL_MAX）
;
; 速度越快尾迹越长：trail = |RocketVelFp| >> 4
;   两次算术右移（÷16）把 8.8 定点速度映射到像素行数
;   例：|v|≈900(0x384) → 900/16≈56，截断到 TRAIL_MAX=18
; ----------------------------------------------------------------------------
GetRocketTrailLen PROC
        PUSH    BX
        MOV     AX, RocketVelFp
        CMP     AX, 0
        JGE     GRTLAbs
        NEG     AX
GRTLAbs:
        MOV     CL, 3
        SAR     AX, CL
        SAR     AX, 1
        CMP     AL, TRAIL_MIN
        JAE     GRTLChkMax
        MOV     AL, TRAIL_MIN
GRTLChkMax:
        CMP     AL, TRAIL_MAX
        JBE     GRTLDone
        MOV     AL, TRAIL_MAX
GRTLDone:
        POP     BX
        RET
GetRocketTrailLen ENDP

; ----------------------------------------------------------------------------
; DrawTrail2W - 在指定 Y 行绘制 2 像素宽的尾迹
; 输入：BX=y, DI=中心 x, AL=颜色
; 在 (x-1,y) 与 (x,y) 各画 1 像素，形成 2px 宽横条
; ----------------------------------------------------------------------------
DrawTrail2W PROC
        PUSH    AX
        PUSH    BX
        PUSH    CX
        MOV     DH, AL
        MOV     CX, DI
        DEC     CX
        MOV     AL, DH
        CALL    PutPixel
        MOV     CX, DI
        MOV     AL, DH
        CALL    PutPixel
        POP     CX
        POP     BX
        POP     AX
        RET
DrawTrail2W ENDP

; ----------------------------------------------------------------------------
; DrawRocket - 绘制上升中的火箭
; 输入：BX=y（头部行）, CX=x（头部中心列）；颜色取自 PartColor[0]
;
; 结构：先向上（Y 增大方向）画尾迹，再在头部位置画 2×2 方块
;   尾迹行数由 GetRocketTrailLen 决定，每行调用 DrawTrail2W
;   头部用 DrawDot2，即当前 (x,y) 为左上角
; ----------------------------------------------------------------------------
DrawRocket PROC
        PUSH    AX
        PUSH    BX
        PUSH    CX
        PUSH    DX
        PUSH    SI
        PUSH    DI
        MOV     SI, BX
        MOV     DI, CX
        XOR     BX, BX
        MOV     DH, PartColor[BX]
        CALL    GetRocketTrailLen
        MOV     DL, AL
        MOV     BX, SI
DRTrail:
        CMP     DL, 0
        JE      DRHead
        INC     BX
        CMP     BX, SCREEN_H
        JAE     DRHead
        MOV     AL, DH
        CALL    DrawTrail2W
DRTNext:
        DEC     DL
        JMP     DRTrail
DRHead:
        MOV     BX, SI
        MOV     CX, DI
        MOV     AL, DH
        CALL    DrawDot2
        POP     DI
        POP     SI
        POP     DX
        POP     CX
        POP     BX
        POP     AX
        RET
DrawRocket ENDP

; ----------------------------------------------------------------------------
; DrawDot - 绘制 3×3 方块（PartSize=3 的爆炸粒子）
; 输入：BX=y, CX=x, AL=颜色（x,y 为方块左上角）
; 双重循环 dy,dx ∈ {-1,0,1}，共 9 次 PutPixel
; ----------------------------------------------------------------------------
DrawDot PROC
        PUSH    AX
        PUSH    BX
        PUSH    CX
        PUSH    DX
        PUSH    SI
        PUSH    DI
        PUSH    BP
        MOV     SI, BX
        MOV     DI, CX
        MOV     DH, AL
        MOV     BX, -1
DDYLoop:
        CMP     BX, 1
        JG      DDExit
        MOV     BP, -1
DDXLoop:
        CMP     BP, 1
        JG      DDYNext
        PUSH    BX
        PUSH    BP
        MOV     AX, SI
        ADD     AX, BX
        MOV     BX, AX
        MOV     AX, DI
        ADD     AX, BP
        MOV     CX, AX
        MOV     AL, DH
        CALL    PutPixel
        POP     BP
        POP     BX
        INC     BP
        JMP     DDXLoop
DDYNext:
        INC     BX
        JMP     DDYLoop
DDExit:
        POP     BP
        POP     DI
        POP     SI
        POP     DX
        POP     CX
        POP     BX
        POP     AX
        RET
DrawDot ENDP

; ----------------------------------------------------------------------------
; DrawDot2 - 绘制 2×2 方块（火箭头部、PartSize=2 的粒子）
; 输入：BX=y, CX=x, AL=颜色（x,y 为方块左上角）
; 双重循环 dy,dx ∈ {-1,0}，共 4 次 PutPixel
; ----------------------------------------------------------------------------
DrawDot2 PROC
        PUSH    AX
        PUSH    BX
        PUSH    CX
        PUSH    DX
        PUSH    SI
        PUSH    DI
        PUSH    BP
        MOV     SI, BX
        MOV     DI, CX
        MOV     DH, AL
        MOV     BX, -1
DD2YLoop:
        CMP     BX, 0
        JG      DD2Exit
        MOV     BP, -1
DD2XLoop:
        CMP     BP, 0
        JG      DD2YNext
        PUSH    BX
        PUSH    BP
        MOV     AX, SI
        ADD     AX, BX
        MOV     BX, AX
        MOV     AX, DI
        ADD     AX, BP
        MOV     CX, AX
        MOV     AL, DH
        CALL    PutPixel
        POP     BP
        POP     BX
        INC     BP
        JMP     DD2XLoop
DD2YNext:
        INC     BX
        JMP     DD2YLoop
DD2Exit:
        POP     BP
        POP     DI
        POP     SI
        POP     DX
        POP     CX
        POP     BX
        POP     AX
        RET
DrawDot2 ENDP

; ----------------------------------------------------------------------------
; UpdateRocketAscent - 火箭物理更新（8.8 定点，每帧调用一次）
;
; 8.8 定点：16 位 DW，高 8 位=整数像素，低 8 位=小数（1/256 像素）
;   RocketPosFp += RocketVelFp     ; 位置累加速度
;   RocketVelFp += ROCKET_ACCEL_FP ; 速度累加加速度（正值→向下，抵消上升）
;   PartY[0] = round(RocketPosFp)  ; (pos + 0x80) / 256 四舍五入到整数行
;
; 屏幕 Y 轴向下为正，初速 ROCKET_V0_FP 为负→向上飞；
; 约 65 帧后 RocketVelFp≥0，UpdateParticles 在顶点触发 TriggerBurst
; ----------------------------------------------------------------------------
UpdateRocketAscent PROC
        PUSH    AX
        MOV     AX, RocketVelFp
        ADD     RocketPosFp, AX
        MOV     AX, ROCKET_ACCEL_FP
        ADD     RocketVelFp, AX
        MOV     AX, RocketPosFp
        ADD     AX, 80H
        XOR     DX, DX
        MOV     BX, 100H
        DIV     BX
        MOV     PartY[0], AX
        POP     AX
        RET
UpdateRocketAscent ENDP

; ----------------------------------------------------------------------------
; DrawParticles - 每帧统一绘制入口（在 ClearScreen 之后调用）
;
; 分支逻辑（三者互斥）：
;   1. 无活跃散射粒子 且 BurstHold=0 且 火箭存活(PartActive[0]=1)
;      → 画火箭（DrawRocket）
;   2. 否则进入散射绘制循环（槽 1..MAX_PART-1）：
;      PartActive=PART_BURST 且 PartLife>0 的粒子，按 PartSize 选：
;        1 → PutPixel（单点）
;        2 → DrawDot2（2×2）
;        3 → DrawDot（3×3）
;   3. 散射循环结束后若 BurstHold>0，递减 BurstHold
;      （粒子已全部消失时仍走此路径，仅用于倒计时，不画任何像素）
;
; 字数组 PartX/PartY 访问：索引 SI 须先 SHL 1（字节偏移 = 索引×2）
; ----------------------------------------------------------------------------
DrawParticles PROC
        PUSH    AX
        PUSH    BX
        PUSH    CX
        PUSH    SI
        PUSH    DI
        CALL    HasBurstParticles
        CMP     AL, 0
        JNE     DPBurstDraw
        CMP     BurstHold, 0
        JNE     DPBurstDraw
        CMP     PartActive[0], 1
        JNE     DPExit
        MOV     SI, 0
        MOV     BX, PartY[SI]
        MOV     CX, PartX[SI]
        MOV     AL, PartColor[SI]
        CALL    DrawRocket
        JMP     DPExit
DPBurstDraw:
        MOV     DI, 1
DPBLoop:
        CMP     DI, MAX_PART
        JGE     DPBDone
        CMP     PartActive[DI], PART_BURST
        JNE     DPBNext
        CMP     PartLife[DI], 0
        JE      DPBNext
        MOV     SI, DI
        SHL     SI, 1
        MOV     BX, PartY[SI]
        MOV     CX, PartX[SI]
        MOV     AL, PartColor[DI]
        PUSH    DI
        MOV     DL, PartSize[DI]
        CMP     DL, 3
        JE      DPBDot3
        CMP     DL, 2
        JE      DPBDot2
        CALL    PutPixel
        JMP     DPBDoneDraw
DPBDot2:
        CALL    DrawDot2
        JMP     DPBDoneDraw
DPBDot3:
        CALL    DrawDot
DPBDoneDraw:
        POP     DI
DPBNext:
        INC     DI
        JMP     DPBLoop
DPBDone:
        CMP     BurstHold, 0
        JE      DPExit
        DEC     BurstHold
DPExit:
        POP     DI
        POP     SI
        POP     CX
        POP     BX
        POP     AX
        RET
DrawParticles ENDP

; ----------------------------------------------------------------------------
; ShortDelay - 控制主循环帧率（三种速度）
;
; 判定顺序：
;   BurstHold≠0 或 仍有散射粒子 → 爆炸阶段
;     INT 15h AH=86h 等待 BURST_USEC（≈20ms）+ FRAME_CPU_LOOP 空转
;   否则 火箭存活(PartActive[0]=1) → 升空阶段
;     INT 15h 等待 ASCENT_USEC（≈12ms）+ FRAME_CPU_LOOP 空转
;   否则 → 空闲（等待重发）
;     LOOP BURST_DELAY 次空转，几乎不占 CPU
; ----------------------------------------------------------------------------
ShortDelay PROC
        PUSH    AX
        PUSH    CX
        PUSH    DX
        CMP     BurstHold, 0
        JNE     SDBurst
        CALL    HasBurstParticles
        CMP     AL, 0
        JNE     SDBurst
        CMP     PartActive[0], 1
        JNE     SDIdle
        MOV     AH, 86H
        MOV     CX, ASCENT_USEC_H
        MOV     DX, ASCENT_USEC_L
        INT     15H
        MOV     CX, FRAME_CPU_LOOP
SDAscCpu:
        LOOP    SDAscCpu
        JMP     SDDone
SDBurst:
        MOV     AH, 86H
        MOV     CX, BURST_USEC_H
        MOV     DX, BURST_USEC_L
        INT     15H
        MOV     CX, FRAME_CPU_LOOP
SDBurstCpu:
        LOOP    SDBurstCpu
        JMP     SDDone
SDIdle:
        MOV     CX, BURST_DELAY
SDBusy: LOOP    SDBusy
SDDone:
        POP     DX
        POP     CX
        POP     AX
        RET
ShortDelay ENDP

; ----------------------------------------------------------------------------
; CheckEsc - 非阻塞检测 Esc（扫描码 1Bh），置 ExitFlag=1
; ----------------------------------------------------------------------------
CheckEsc PROC
        PUSH    AX
        MOV     AH, 01H
        INT     16H
        JZ      CEExit
        MOV     AH, 00H
        INT     16H
        CMP     AL, 1BH
        JNE     CEExit
        MOV     ExitFlag, 1
CEExit: POP     AX
        RET
CheckEsc ENDP

; ----------------------------------------------------------------------------
; Rand - 线性同余伪随机数发生器（LCG）
;   seed = seed × 8405h + 1（模 2^16）
; 输出：AX = 新的 RandSeed；调用方取低字节或做取模
; ----------------------------------------------------------------------------
Rand PROC
        PUSH    DX
        PUSH    BX
        MOV     AX, RandSeed
        MOV     BX, 8405H
        MUL     BX
        INC     AX
        MOV     RandSeed, AX
        POP     BX
        POP     DX
        RET
Rand ENDP

; ----------------------------------------------------------------------------
; RandMod - 生成 [0, CL-1] 均匀随机整数
; 输入：CL = 上界（除数）；输出：AL = 余数
; 实现：Rand() 后 DIV CL，商丢弃，余数在 AH→AL
; ----------------------------------------------------------------------------
RandMod PROC
        PUSH    BX
        CALL    Rand
        XOR     AH, AH
        DIV     CL
        MOV     AL, AH
        POP     BX
        RET
RandMod ENDP

; ============================================================================
; 游戏逻辑：发射 → 上升 → 爆炸 → 散射 → 自动重发
; ============================================================================

; ----------------------------------------------------------------------------
; LaunchRocket - 发射新一发烟花（程序启动与 CheckRelaunch 自动重发时调用）
;
; 步骤：
;   1. 取 ThemeIdx 为主题，写入 BurstTheme，火箭颜色=ThemeRocketTab[主题]
;   2. 初始化槽 0（火箭）：
;        位置 (160, ROCKET_START_Y)，PartActive=1
;        RocketPosFp = ROCKET_START_Y × 256（8.8 定点，与 PartY 对齐）
;        RocketVelFp = ROCKET_V0_FP（负值，向上）
;   3. 清空槽 1..MAX_PART-1 的全部粒子字段（坐标/速度/寿命/Active）
;   4. ThemeIdx 循环递增（0..5 金/绿/红/蓝/紫/青）
;   5. 复位 RelaunchDly、BurstHold、BurstFired
;
; 注意：不在此清屏，主循环每帧 ClearScreen 后重绘
; ----------------------------------------------------------------------------
LaunchRocket PROC
        PUSH    AX
        PUSH    BX
        PUSH    SI
        MOV     AL, ThemeIdx
        MOV     BurstTheme, AL          ; 本发爆炸配色主题
        MOV     BL, AL
        XOR     BH, BH
        MOV     AL, ThemeRocketTab[BX]  ; 火箭颜色
        XOR     SI, SI
        MOV     PartX[SI], 160          ; 屏幕水平居中
        MOV     PartY[SI], ROCKET_START_Y
        MOV     PartColor[SI], AL
        MOV     PartActive[SI], 1       ; 槽 0 = 火箭
        MOV     AX, ROCKET_START_Y
        MOV     BX, 100H                ; ×256 → 8.8 定点整数部分
        MUL     BX
        MOV     RocketPosFp, AX
        MOV     RocketVelFp, ROCKET_V0_FP
        MOV     BX, 1
LRClr:
        CMP     BX, MAX_PART
        JGE     LRExit
        MOV     PartActive[BX], 0       ; 释放爆炸粒子槽
        MOV     SI, BX
        SHL     SI, 1                  ; 字数组字节偏移
        MOV     PartX[SI], 0
        MOV     PartY[SI], 0
        MOV     PartXFp[SI], 0
        MOV     PartYFp[SI], 0
        MOV     PartVelXFp[SI], 0
        MOV     PartVelYFp[SI], 0
        MOV     PartLife[BX], 0
        INC     BX
        JMP     LRClr
LRExit:
        INC     ThemeIdx                ; 下一发换主题
        CMP     ThemeIdx, THEME_COUNT
        JB      LRThemeOk
        MOV     ThemeIdx, 0
LRThemeOk:
        MOV     RelaunchDly, 0
        MOV     BurstHold, 0
        MOV     BurstFired, 0
        POP     SI
        POP     BX
        POP     AX
        RET
LaunchRocket ENDP

; ----------------------------------------------------------------------------
; TriggerBurst - 火箭到达顶点时触发爆炸（由 UpdateParticles 调用）
;
; 步骤：
;   1. 记录爆炸中心 BurstX/BurstY = 火箭当前 PartX[0]/PartY[0]
;   2. BurstFired=1，PartActive[0]=0（火箭槽退役）
;   3. 清空槽 1..MAX_PART-1 旧粒子（防止残留）
;   4. SpawnPyBurst：在槽 1 起连续生成 PY_PART_CNT=110 个散射粒子
;   5. TBSpread：对每个新粒子立即调用一次 UpdateBurstPart
;      （爆炸当帧先扩散一步，视觉上更有爆发感）
;   6. BurstHold=80：爆炸后额外保持约 80 帧的「散射阶段」帧率
; ----------------------------------------------------------------------------
TriggerBurst PROC
        PUSH    AX
        PUSH    BX
        PUSH    CX
        PUSH    SI
        PUSH    DI
        XOR     SI, SI
        MOV     AX, PartX[SI]
        MOV     BurstX, AX              ; 爆炸中心 X
        MOV     AX, PartY[SI]
        MOV     BurstY, AX              ; 爆炸中心 Y
        MOV     BurstFired, 1
        MOV     PartActive[0], 0        ; 火箭不再绘制/更新
        MOV     SI, 1
TBClr:
        CMP     SI, MAX_PART
        JGE     TBSpawn
        MOV     PartActive[SI], 0
        MOV     BYTE PTR PartLife[SI], 0
        INC     SI
        JMP     TBClr
TBSpawn:
        CALL    SpawnPyBurst            ; 填充槽 1..110
        MOV     SI, 1
TBSpread:
        CMP     SI, MAX_PART
        JGE     TBSpreadDone
        CMP     PartActive[SI], PART_BURST
        JNE     TBSpreadNext
        CALL    UpdateBurstPart         ; 首帧预扩散
TBSpreadNext:
        INC     SI
        JMP     TBSpread
TBSpreadDone:
        MOV     BurstHold, 80           ; 散射阶段倒计时
        POP     DI
        POP     SI
        POP     CX
        POP     BX
        POP     AX
        RET
TriggerBurst ENDP

; ----------------------------------------------------------------------------
; ApplySpeedScale - 对 8.8 定点速度做随机缩放
; 输入：AX = 未缩放速度，CX = 缩放因子（2..31）
; 输出：AX = AX × CX ÷ 16（算术右移 SPD_SCALE_DIV=4 位）
;
; 用于 SPBAddOne：同一方向的粒子因缩放不同而飞距各异
; ----------------------------------------------------------------------------
ApplySpeedScale PROC
        PUSH    BX
        MOV     BX, CX
        IMUL    BX
        MOV     CL, SPD_SCALE_DIV
        SAR     AX, CL
        POP     BX
        RET
ApplySpeedScale ENDP

; ----------------------------------------------------------------------------
; UpdateBurstPart - 更新单个散射粒子的物理（输入 SI = 槽号）
;
; 每帧：
;   PartVelYFp += GRAVITY_FP        ; Y 向下加速（重力）
;   PartXFp    += PartVelXFp        ; 亚像素位置累加
;   PartYFp    += PartVelYFp
;
; 亚像素进位到整数坐标（8.8 → 像素）：
;   delta_x = PartXFp >> 8;  PartX += delta_x;  PartXFp &= 0FFh（保留小数）
;   delta_y = PartYFp >> 8;  PartY += delta_y;  PartYFp &= 0FFh
;
; 无水平阻力；PartVelXFp 恒定，仅 Y 方向受重力影响
; ----------------------------------------------------------------------------
UpdateBurstPart PROC
        PUSH    AX
        PUSH    BX
        PUSH    CX
        PUSH    DX
        MOV     BX, SI
        SHL     BX, 1                   ; 字数组偏移
        MOV     AX, PartVelYFp[BX]
        ADD     AX, GRAVITY_FP          ; vy += 重力
        MOV     PartVelYFp[BX], AX
        MOV     AX, PartVelXFp[BX]
        ADD     PartXFp[BX], AX         ; 亚像素 X 累加
        MOV     AX, PartVelYFp[BX]
        ADD     PartYFp[BX], AX         ; 亚像素 Y 累加
        MOV     AX, PartXFp[BX]
        MOV     CL, 8
        SAR     AX, CL                  ; 取整数增量
        ADD     PartX[BX], AX
        MOV     AX, PartXFp[BX]
        AND     AX, 0FFH                ; 保留小数部分
        MOV     PartXFp[BX], AX
        MOV     AX, PartYFp[BX]
        SAR     AX, CL
        ADD     PartY[BX], AX
        MOV     AX, PartYFp[BX]
        AND     AX, 0FFH
        MOV     PartYFp[BX], AX
        POP     DX
        POP     CX
        POP     BX
        POP     AX
        RET
UpdateBurstPart ENDP

; ----------------------------------------------------------------------------
; HasBurstParticles - 扫描槽 1..MAX_PART-1 是否存在活跃散射粒子
; 输出：AL=1 至少有一个 PartActive=PART_BURST；AL=0 全部非散射
; 用于 DrawParticles / ShortDelay 判断当前处于爆炸还是火箭阶段
; ----------------------------------------------------------------------------
HasBurstParticles PROC
        PUSH    BX
        PUSH    SI
        MOV     BX, 1
HBPLoop:
        CMP     BX, MAX_PART
        JGE     HBPNo
        CMP     PartActive[BX], PART_BURST
        JE      HBPYes
        INC     BX
        JMP     HBPLoop
HBPYes:
        MOV     AL, 1
        JMP     HBPExit
HBPNo:
        XOR     AL, AL
HBPExit:
        POP     SI
        POP     BX
        RET
HasBurstParticles ENDP

; ----------------------------------------------------------------------------
; SpawnPyBurst - 从爆炸中心批量生成 PY_PART_CNT=110 个散射粒子
;
; DI 从 1 递增，连续调用 SPBAddOne 共 110 次；
; 方向取自 PyDirVX/VY 表（预计算的 110 个近似单位向量，均匀环向分布）
; 槽 111 保留空闲（MAX_PART=112，0=火箭槽）
; ----------------------------------------------------------------------------
SpawnPyBurst PROC
        PUSH    AX
        PUSH    BX
        PUSH    CX
        PUSH    DX
        PUSH    SI
        PUSH    DI
        PUSH    BP
        MOV     DI, 1
        MOV     BP, PY_PART_CNT
SPBLoop:
        CMP     BP, 0
        JE      SPBDone
        CALL    SPBAddOne
        DEC     BP
        JMP     SPBLoop
SPBDone:
        POP     BP
        POP     DI
        POP     SI
        POP     DX
        POP     CX
        POP     BX
        POP     AX
        RET
SpawnPyBurst ENDP

; ----------------------------------------------------------------------------
; PickThemeColor - 从当前 BurstTheme 的调色板条目中随机取色
; 输出：AL = VGA 调色板索引
;
; ThemeColors 按主题分块，每块 THEME_MAX_COLORS=9 字节：
;   索引 = ThemeIdx × 9 + random(0 .. ThemeColorCntTab[主题]-1)
; 金主题 9 色，其余主题各 5 色
; ----------------------------------------------------------------------------
PickThemeColor PROC
        PUSH    BX
        PUSH    CX
        MOV     BL, BurstTheme
        XOR     BH, BH
        MOV     CL, ThemeColorCntTab[BX]
        CALL    RandMod
        MOV     CH, AL
        MOV     BL, BurstTheme
        XOR     BH, BH
        MOV     AL, THEME_MAX_COLORS
        MUL     BL
        MOV     BX, AX
        MOV     AL, CH
        CBW
        ADD     BX, AX
        MOV     AL, ThemeColors[BX]
        POP     CX
        POP     BX
        RET
PickThemeColor ENDP

; ----------------------------------------------------------------------------
; SPBAddOne - 在槽 DI 创建一个散射粒子，然后 DI++
;
; 出生：PartX/Y = BurstX/Y（爆炸中心），亚像素 PartXFp/YFp = 0
;
; 初速度（8.8 定点）：
;   scale = random(SPD_SCALE_MIN .. SPD_SCALE_MIN+SPD_SCALE_RNG-1)  ; 2..31
;   vx_fp = PyDirVX[粒子序号] × PY_SPEED_MUL(80) × scale ÷ 16
;   vy_fp = PyDirVY[粒子序号] × PY_SPEED_MUL(80) × scale ÷ 16
;   粒子序号 = DI-1（与方向表下标对应）
;
; 其余属性：
;   PartLife = LIFE_MIN + random(LIFE_RNG)   ; 40..70 帧
;   PartColor = PickThemeColor()
;   PartSize  = random(1..3)                 ; 1px / 2×2 / 3×3
;   PartActive = PART_BURST(3)
; ----------------------------------------------------------------------------
SPBAddOne PROC
        PUSH    AX
        PUSH    BX
        PUSH    CX
        PUSH    SI
        MOV     BX, DI
        DEC     BX                      ; 方向表下标 = 槽号-1
        MOV     SI, DI
        SHL     SI, 1
        MOV     AX, BurstX
        MOV     PartX[SI], AX           ; 从爆炸中心出生
        MOV     AX, BurstY
        MOV     PartY[SI], AX
        MOV     WORD PTR PartXFp[SI], 0
        MOV     WORD PTR PartYFp[SI], 0
        MOV     CL, SPD_SCALE_RNG
        CALL    RandMod
        ADD     AL, SPD_SCALE_MIN       ; 速度缩放 2..31
        CBW
        PUSH    AX
        MOV     BX, DI
        DEC     BX
        MOV     AL, PyDirVX[BX]         ; 方向分量 -6..+6
        CBW
        MOV     BX, PY_SPEED_MUL        ; ×80
        IMUL    BX
        POP     CX
        PUSH    CX
        CALL    ApplySpeedScale         ; ×scale÷16 → PartVelXFp
        MOV     SI, DI
        SHL     SI, 1
        MOV     PartVelXFp[SI], AX
        MOV     BX, DI
        DEC     BX
        MOV     AL, PyDirVY[BX]
        CBW
        MOV     BX, PY_SPEED_MUL
        IMUL    BX
        POP     CX
        CALL    ApplySpeedScale         ; → PartVelYFp
        MOV     SI, DI
        SHL     SI, 1
        MOV     PartVelYFp[SI], AX
        MOV     CL, LIFE_RNG
        CALL    RandMod
        ADD     AL, LIFE_MIN            ; 寿命 40..70 帧
        MOV     PartLife[DI], AL
        CALL    PickThemeColor
        MOV     PartColor[DI], AL
        MOV     CL, 3
        CALL    RandMod
        INC     AL                      ; 尺寸 1..3
        MOV     PartSize[DI], AL
        MOV     BYTE PTR PartActive[DI], PART_BURST
        INC     DI                      ; 下一空闲槽
        POP     SI
        POP     CX
        POP     BX
        POP     AX
        RET
SPBAddOne ENDP

; ----------------------------------------------------------------------------
; UpdateParticles - 粒子系统主更新（每帧最先调用）
;
; 遍历槽 0..MAX_PART-1，按 PartActive 分派：
;   0        → 跳过（空闲槽）
;   1        → 火箭：若未爆炸则 UpdateRocketAscent
;   PART_BURST(3) → 散射：UpdateBurstPart + PartLife--
;                   寿命归零则 PartActive=0
;
; 遍历结束后 UPApexCheck（顶点检测，与槽循环分离）：
;   条件：BurstFired=0 且 火箭存活 且 RocketVelFp≥0
;   → 速度由负变非负，视为到达顶点，调用 TriggerBurst
;   （RocketVelFp<0 表示仍在上升）
; ----------------------------------------------------------------------------
UpdateParticles PROC
        PUSH    AX
        PUSH    BX
        PUSH    SI
        JMP     UPStart
UPExit:
        POP     SI
        POP     BX
        POP     AX
        RET
UPStart:
        XOR     SI, SI
UPLoop:
        CMP     SI, MAX_PART
        JGE     UPApexCheck
        CMP     PartActive[SI], 0
        JE      UPNext
        CMP     PartActive[SI], 1
        JE      UPRocket
        CMP     PartActive[SI], PART_BURST
        JNE     UPNext
        MOV     AL, PartLife[SI]
        CMP     AL, 0
        JE      UPDeactivate
        CALL    UpdateBurstPart
        DEC     BYTE PTR PartLife[SI]   ; 每帧减寿
        JMP     UPNext
UPRocket:
        CMP     BurstFired, 0
        JNE     UPNext                  ; 已爆炸则不再更新火箭
        CALL    UpdateRocketAscent
        JMP     UPNext
UPDeactivate:
        MOV     PartActive[SI], 0       ; 散射粒子消亡
UPNext:
        INC     SI
        JMP     UPLoop
UPApexCheck:
        CMP     BurstFired, 0
        JNE     UPExit
        CMP     PartActive[0], 1
        JNE     UPExit
        MOV     AX, RocketVelFp
        CMP     AX, 0
        JL      UPExit                  ; 负速度 = 仍向上
        CALL    TriggerBurst
        JMP     UPExit
UpdateParticles ENDP

; ----------------------------------------------------------------------------
; CheckRelaunch - 散射结束后自动发射下一发
;
; 每帧扫描 PartActive[0..MAX_PART-1]：
;   任一槽非 0 → 仍有活动物体，RelaunchDly 清零并返回
;   全部空闲   → RelaunchDly++；累计到 75 帧后调用 LaunchRocket
;
; 75 帧空闲 ≈ 给观众短暂停顿，再开始下一发（主题自动轮换）
; ----------------------------------------------------------------------------
CheckRelaunch PROC
        PUSH    AX
        PUSH    SI
        XOR     SI, SI
CRLoop:
        CMP     SI, MAX_PART
        JGE     CRAllOff
        CMP     PartActive[SI], 0
        JE      CRNext
        POP     SI
        POP     AX
        MOV     RelaunchDly, 0
        RET
CRNext:
        INC     SI
        JMP     CRLoop
CRAllOff:
        POP     SI
        POP     AX
        CMP     RelaunchDly, 75
        JAE     CRGo
        INC     RelaunchDly
        RET
CRGo:
        CALL    LaunchRocket
        RET
CheckRelaunch ENDP

END MAIN
