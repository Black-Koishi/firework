; Single Firework - VGA mode 13h (320x200), MASM 5.x

.MODEL SMALL
.STACK 400H

SCREEN_W     EQU 320
SCREEN_H     EQU 200
MAX_PART     EQU 112
PY_PART_CNT  EQU 110
; 320x200: visible spray without filling the screen
PY_SPD_MIN   EQU 20
PY_SPD_RNG   EQU 12
GRAVITY_FP   EQU 30
DRAG_SHIFT   EQU 6
PY_SPEED_MUL EQU 50H
SPD_SCALE_MIN EQU 2
SPD_SCALE_RNG EQU 30
SPD_SCALE_DIV EQU 4
THEME_COUNT    EQU 6
THEME_MAX_COLORS EQU 9
FADE_STEP    EQU 1
LIFE_MIN     EQU 40
LIFE_RNG     EQU 31
PY_BASE_SPD  EQU 2C0H
BURST_COUNT  EQU 56
GOLD_COLOR   EQU 44
WHITE_COLOR  EQU 255
TRAIL_MAX    EQU 18
TRAIL_MIN    EQU 1
TRAIL_WID    EQU 4
TRAIL_NEAR   EQU 6
PART_BURST   EQU 3
ROCKET_START_Y  EQU SCREEN_H - 8
; v0=-900,a=14 -> v=0 at ~65 frames, rise~115px, apex y~77 (F=ma)
ROCKET_V0_FP    EQU 0FC7CH
ROCKET_ACCEL_FP EQU 14
; ~65 frames x ~33ms ~= 2.1s wall clock to v=0 burst
ASCENT_USEC_H   EQU 0
ASCENT_USEC_L   EQU 2EE0H
FRAME_CPU_LOOP  EQU 400H
BURST_RADIUS_MAX EQU 5
BURST_USEC_H     EQU 0
BURST_USEC_L     EQU 04D19H
BURST_DELAY      EQU 0400H
SOUND_OFF        EQU 0
SOUND_ASCENT     EQU 1
SOUND_VICTORY    EQU 2
SOUND_ASCENT_BASE EQU 120
SOUND_ASCENT_STEP EQU 7
SOUND_ASCENT_MAX  EQU 520
VICTORY_LEN       EQU 12
VICTORY_TICK_DIV  EQU 2

.DATA
    RandSeed     DW 0
    ExitFlag     DB 0
    FrameCnt     DW 0
    RelaunchDly  DB 0
    RocketPrevY  DW 0
    RocketTrailLen DB 0
    RocketPosFp  DW 0
    RocketVelFp  DW 0
    AscentFrame  DW 0
    BurstHold    DB 0
    FlashTimer   DB 0
    BurstX       DW 0
    BurstY       DW 0
    BurstIdx     DB 0
    BurstRadius  DB 0
    BurstExpandDly DB 0
    BurstFired     DB 0
    ThemeIdx       DB 0
    BurstTheme     DB 0
    SoundMode      DB 0
    SoundStep      DB 0
    SoundTick      DB 0
    ; SMB1 Course Clear: G5-C6-E6-C6-E6-G6-E6-C6-D6-G6 + hold
    VictoryFanfareTab DW 784,1047,1319,1047,1319,1568,1319,1047,1175,1568,1568,0
    ParticleMode   DB 0
    RingInnerSq    DW 0
    RingOuterSq    DW 0
    RingRad        DB 0
    TrailCnt       DB 0
    TrailX         DW 8 DUP(0)
    TrailY         DW 8 DUP(0)
    PartBurstIdx DB MAX_PART DUP(0)
    CosTab32     DB 4,4,4,3,3,2,2,1,0,0FFH,0FEH,0FEH,0FDH,0FDH,0FCH,0FCH
                 DB 0FCH,0FCH,0FCH,0FDH,0FDH,0FEH,0FEH,0FFH,0,1,2,2,3,3,4,4
    SinTab32     DB 0,1,2,2,3,3,4,4,4,4,4,3,3,2,2,1
                 DB 0,0FFH,0FEH,0FEH,0FDH,0FDH,0FCH,0FCH,0FCH,0FCH,0FCH,0FDH,0FDH,0FEH,0FEH,0FFH
    ThemeColorCntTab DB 9,5,5,5,5,5
    ThemeRocketTab   DB 44,201,220,230,240,190
    ThemeColors      DB 44,45,46,47,249,250,251,252,253
                     DB 201,206,210,211,212,0,0,0,0
                     DB 220,221,222,223,224,0,0,0,0
                     DB 230,231,232,233,234,0,0,0,0
                     DB 240,241,242,243,244,0,0,0,0
                     DB 190,191,192,193,194,0,0,0,0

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

    BurstTabVX   DB 6,6,6,6,5,5,5,4,4,3,3,2,1,1,0
                 DB 0FFH,0FFH,0FEH,0FDH,0FDH,0FCH,0FCH,0FBH,0FBH,0FBH
                 DB 0FAH,0FAH,0FAH,0FAH,0FAH,0FAH,0FAH,0FBH,0FBH,0FBH
                 DB 0FCH,0FCH,0FDH,0FDH,0FEH,0FFH,0FFH,0,1,1,2,3,3,4,4,5,5,5,6,6,6
    BurstTabVY   DB 0,1,1,2,3,3,4,4,5,5,5,6,6,6,6
                 DB 6,6,6,5,5,5,4,4,3,3,2,1,1,0
                 DB 0FFH,0FFH,0FEH,0FDH,0FDH,0FCH,0FCH,0FBH,0FBH,0FBH
                 DB 0FAH,0FAH,0FAH,0FAH,0FAH,0FAH,0FAH,0FBH,0FBH,0FBH
                 DB 0FCH,0FCH,0FDH,0FDH,0FEH,0FFH,0FFH
    BurstColors  DB BURST_COUNT DUP(GOLD_COLOR)

    PartX        DW MAX_PART DUP(0)
    PartY        DW MAX_PART DUP(0)
    PartXFp      DW MAX_PART DUP(0)
    PartYFp      DW MAX_PART DUP(0)
    PartVelXFp   DW MAX_PART DUP(0)
    PartVelYFp   DW MAX_PART DUP(0)
    PartColor    DB MAX_PART DUP(0)
    PartSize     DB MAX_PART DUP(2)
    PartLife     DB MAX_PART DUP(0)
    PartActive   DB MAX_PART DUP(0)
    SparkOff     DB 0FDH,0FEH,0FFH,0,1,2,3

.CODE
MAIN PROC
        MOV     AX, @DATA
        MOV     DS, AX

        MOV     AH, 00H
        INT     1AH
        MOV     RandSeed, DX

        CALL    InitVGA
        CALL    InitPalette
        CALL    InitThemePalette
        CALL    LaunchRocket

MainLoop:
        CALL    CheckEsc
        CMP     ExitFlag, 1
        JNE     MainWork
        CALL    SpeakerOff
        MOV     AX, 0003H
        INT     10H
        MOV     AX, 4C00H
        INT     21H
        JMP     MainLoop
MainWork:
        INC     FrameCnt
        CALL    CheckSpace
        CALL    UpdateParticles
        CALL    UpdateSound
        CALL    CheckBurstDone
        CMP     BurstHold, 0
        JNE     DoClr
        CALL    HasBurstParticles
        CMP     AL, 0
        JNE     DoClr
        CMP     ParticleMode, 1
        JE      DoClr
        CMP     PartActive[0], 1
        JNE     SkipClr
        CMP     BurstFired, 0
        JNE     DoClr
        CALL    EraseRocket
        JMP     SkipClr
DoClr:
        CALL    ClearScreen
SkipClr:
        CALL    DrawParticles
        CMP     PartActive[0], 1
        JNE     SkipPrev
        MOV     AX, PartY[0]
        MOV     RocketPrevY, AX
SkipPrev:
        CALL    CheckRelaunch
        CALL    ShortDelay
        JMP     MainLoop
MAIN ENDP

InitVGA PROC
        MOV     AX, 0013H
        INT     10H
        RET
InitVGA ENDP

InitPalette PROC
        PUSH    AX
        PUSH    BX
        PUSH    DX
        MOV     DX, 3C8H
        XOR     AX, AX
        OUT     DX, AL
        INC     DX
        XOR     BX, BX
PalLoop:
        MOV     AL, BL
        MOV     AH, AL
        MOV     DX, 3C8H
        OUT     DX, AL
        INC     DX
        XOR     AX, AX
        OUT     DX, AL
        OUT     DX, AL
        OUT     DX, AL
        INC     BX
        CMP     BX, 256
        JL      PalLoop
        POP     DX
        POP     BX
        POP     AX
        RET
InitPalette ENDP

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

; palette entries for all rotating themes (base is black from InitPalette)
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

FadeScreen PROC
        PUSH    AX
        PUSH    CX
        PUSH    DI
        PUSH    ES
        MOV     AX, 0A000H
        MOV     ES, AX
        MOV     CX, 64000
        XOR     DI, DI
FadeLoop:
        MOV     AL, ES:[DI]
        CMP     AL, FADE_STEP
        JB      FadeZero
        SUB     AL, FADE_STEP
        MOV     ES:[DI], AL
        JMP     FadeNext
FadeZero:
        MOV     BYTE PTR ES:[DI], 0
FadeNext:
        INC     DI
        LOOP    FadeLoop
        POP     ES
        POP     DI
        POP     CX
        POP     AX
        RET
FadeScreen ENDP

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

; erase previous rocket+trail band only (fast vs full clear)
EraseRocket PROC
        PUSH    AX
        PUSH    BX
        PUSH    CX
        PUSH    DI
        PUSH    ES
        PUSH    SI
        MOV     AX, 0A000H
        MOV     ES, AX
        MOV     BX, RocketPrevY
        SUB     BX, 2
        MOV     SI, RocketPrevY
        ADD     SI, TRAIL_MAX
        ADD     SI, 12
ERLoop:
        CMP     BX, SI
        JG      ERExit
        CMP     BX, 0
        JL      ERNext
        CMP     BX, SCREEN_H
        JGE     ERNext
        MOV     AX, BX
        MOV     CX, 320
        MUL     CX
        ADD     AX, 158
        MOV     DI, AX
        MOV     CX, 4
        XOR     AL, AL
        CLD
        REP     STOSB
ERNext:
        INC     BX
        JMP     ERLoop
ERExit:
        POP     SI
        POP     ES
        POP     DI
        POP     CX
        POP     BX
        POP     AX
        RET
EraseRocket ENDP

; BX=y, CX=x, AL=color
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

AddSigned PROC
        CMP     DL, 80H
        JAE     ASNeg
        XOR     DH, DH
        ADD     AX, DX
        RET
ASNeg:
        NEG     DL
        XOR     DH, DH
        SUB     AX, DX
        RET
AddSigned ENDP

; 7x7 spark, white core + colored ring
DrawSpark PROC
        MOV     DH, AL
        PUSH    BP
        PUSH    AX
        PUSH    BX
        PUSH    CX
        PUSH    DX
        PUSH    SI
        PUSH    DI
        MOV     SI, BX
        MOV     DI, CX
        MOV     AL, DH
        CALL    PutPixel
        XOR     BP, BP
DSYLoop:
        CMP     BP, 7
        JAE     DSExit
        XOR     BX, BX
DSXLoop:
        CMP     BX, 7
        JAE     DSYNext
        PUSH    AX
        PUSH    BX
        PUSH    CX
        PUSH    DX
        MOV     AL, SparkOff[BP]
        MOV     DL, AL
        MOV     AX, SI
        CALL    AddSigned
        PUSH    AX
        MOV     AL, SparkOff[BX]
        MOV     DL, AL
        MOV     AX, DI
        CALL    AddSigned
        MOV     CX, AX
        POP     BX
        MOV     AL, DH
        CALL    PutPixel
        POP     DX
        POP     CX
        POP     BX
        POP     AX
        INC     BX
        JMP     DSXLoop
DSYNext:
        INC     BP
        JMP     DSYLoop
DSExit:
        POP     DI
        POP     SI
        POP     DX
        POP     CX
        POP     BX
        POP     AX
        POP     BP
        RET
DrawSpark ENDP

; SI=head y, DI=x: erase column strip between prev and current head
TrimRocketCol PROC
        PUSH    AX
        PUSH    BX
        PUSH    CX
        PUSH    DX
        MOV     BX, SI
        MOV     AX, RocketPrevY
        CMP     AX, BX
        JAE     TRCFromCur
        XCHG    AX, BX
TRCFromCur:
        MOV     DX, AX
        XOR     AH, AH
        MOV     AL, TRAIL_MAX
        ADD     DX, AX
        ADD     DX, 3
        CMP     DX, SCREEN_H
        JB      TRCHiOk
        MOV     DX, SCREEN_H
TRCHiOk:
TRCY:
        CMP     BX, DX
        JAE     TRCDone
        MOV     CX, DI
        SUB     CX, TRAIL_WID
TRCX:
        MOV     AX, DI
        ADD     AX, TRAIL_WID
        CMP     CX, AX
        JA      TRCYNext
        PUSH    BX
        PUSH    CX
        XOR     AX, AX
        CALL    PutPixel
        POP     CX
        POP     BX
        INC     CX
        JMP     TRCX
TRCYNext:
        INC     BX
        JMP     TRCY
TRCDone:
        POP     DX
        POP     CX
        POP     BX
        POP     AX
        RET
TrimRocketCol ENDP

; AL=trail length from |RocketVelFp|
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

; BX=y, DI=center x, AL=color -> 2px-wide trail row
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

; AL=color, BX=y, CX=center x, DL=segment from head (1=nearest)
DrawTrailRow PROC
        PUSH    AX
        PUSH    BX
        PUSH    CX
        PUSH    DX
        PUSH    SI
        PUSH    DI
        MOV     DH, AL
        MOV     DI, CX
        MOV     AL, TRAIL_WID
        CMP     DL, TRAIL_NEAR
        JA      DTRMid
        ADD     AL, 3
        JMP     DTRSetW
DTRMid:
        CMP     DL, 12
        JA      DTRSetW
        INC     AL
DTRSetW:
        CBW
        MOV     BL, AL
        XOR     BH, BH
        NEG     AX
        MOV     SI, AX
DTRX:
        MOV     CX, DI
        ADD     CX, SI
        MOV     AL, DH
        PUSH    BX
        CALL    PutPixel
        POP     BX
        INC     SI
        CMP     SI, BX
        JLE     DTRX
        POP     DI
        POP     SI
        POP     DX
        POP     CX
        POP     BX
        POP     AX
        RET
DrawTrailRow ENDP

; 2x2 head + 2px trail, color from PartColor[0]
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
        MOV     RocketTrailLen, AL
        MOV     DL, RocketTrailLen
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

; BX=y CX=x AL=color, draws 3x3 dot (signed -1..1 loop; byte CMP breaks on 0FFH)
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

; BX=y CX=x AL=color, draws 2x2 dot (burst particles)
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

; 8.8 fixed-point: pos+=vel, vel+=accel; round to pixel for PartY[0]
UpdateRocketAscent PROC
        PUSH    AX
        INC     AscentFrame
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

DrawParticles PROC
        PUSH    AX
        PUSH    BX
        PUSH    CX
        PUSH    SI
        PUSH    DI
        CMP     FlashTimer, 0
        JE      DPNoFlash
        CMP     BurstFired, 0
        JE      DPNoFlash
        MOV     AX, BurstY
        CMP     AX, 20
        JL      DPNoFlash
        CALL    DrawBurstFlash
        DEC     FlashTimer
DPNoFlash:
        CMP     BurstHold, 0
        JNE     DPBurstDraw
        CALL    HasBurstParticles
        CMP     AL, 0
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
        OR      AL, AL
        JNZ     DPBGo
        MOV     BL, BurstTheme
        XOR     BH, BH
        MOV     AL, ThemeRocketTab[BX]
DPBGo:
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

; BX = frequency Hz -> PC speaker square wave
SetSpeakerFreq PROC
        PUSH    AX
        PUSH    BX
        PUSH    DX
        CMP     BX, 40
        JAE     SSFHzOk
        MOV     BX, 40
SSFHzOk:
        MOV     AX, 34DCH
        MOV     DX, 12H
        DIV     BX
        PUSH    AX
        MOV     AL, 0B6H
        OUT     43H, AL
        POP     AX
        OUT     42H, AL
        MOV     AL, AH
        OUT     42H, AL
        IN      AL, 61H
        OR      AL, 03H
        OUT     61H, AL
        POP     DX
        POP     BX
        POP     AX
        RET
SetSpeakerFreq ENDP

SpeakerOff PROC
        PUSH    AX
        IN      AL, 61H
        AND     AL, 0FCH
        OUT     61H, AL
        POP     AX
        RET
SpeakerOff ENDP

SoundStop PROC
        MOV     SoundMode, SOUND_OFF
        CALL    SpeakerOff
        RET
SoundStop ENDP

UpdateSoundAscent PROC
        PUSH    AX
        PUSH    BX
        CMP     PartActive[0], 1
        JNE     USASStop
        CMP     BurstFired, 0
        JNE     USASStop
        MOV     AX, AscentFrame
        MOV     BX, SOUND_ASCENT_STEP
        MUL     BX
        ADD     AX, SOUND_ASCENT_BASE
        CMP     AX, SOUND_ASCENT_MAX
        JBE     USASSet
        MOV     AX, SOUND_ASCENT_MAX
USASSet:
        MOV     BX, AX
        CALL    SetSpeakerFreq
        POP     BX
        POP     AX
        RET
USASStop:
        CALL    SoundStop
        POP     BX
        POP     AX
        RET
UpdateSoundAscent ENDP

UpdateSoundVictory PROC
        PUSH    AX
        PUSH    BX
        INC     SoundTick
        MOV     AL, SoundTick
        CMP     AL, VICTORY_TICK_DIV
        JB      USVExit
        MOV     SoundTick, 0
        CMP     SoundStep, VICTORY_LEN
        JAE     USVStop
        MOV     BL, SoundStep
        XOR     BH, BH
        SHL     BX, 1
        MOV     BX, VictoryFanfareTab[BX]
        OR      BX, BX
        JZ      USVRest
        CALL    SetSpeakerFreq
        JMP     USVNext
USVRest:
        CALL    SpeakerOff
USVNext:
        INC     SoundStep
        CMP     SoundStep, VICTORY_LEN
        JB      USVExit
USVStop:
        CALL    SoundStop
USVExit:
        POP     BX
        POP     AX
        RET
UpdateSoundVictory ENDP

UpdateSound PROC
        PUSH    AX
        CMP     SoundMode, SOUND_OFF
        JE      USDone
        CMP     SoundMode, SOUND_ASCENT
        JE      USAsc
        CALL    UpdateSoundVictory
        JMP     USDone
USAsc:
        CALL    UpdateSoundAscent
USDone:
        POP     AX
        RET
UpdateSound ENDP

ShortDelay PROC
        PUSH    AX
        PUSH    CX
        PUSH    DX
        CMP     BurstHold, 0
        JNE     SDBurst
        CMP     ParticleMode, 0
        JNE     SDBurst
        CALL    HasBurstParticles
        CMP     AL, 0
        JE      SDAscent
SDBurst:
        MOV     AH, 86H
        MOV     CX, BURST_USEC_H
        MOV     DX, BURST_USEC_L
        INT     15H
        MOV     CX, FRAME_CPU_LOOP
SDBurstCpu:
        LOOP    SDBurstCpu
        JMP     SDDone
SDAscent:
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
SDIdle:
        MOV     CX, BURST_DELAY
SDBusy: LOOP    SDBusy
SDDone:
        POP     DX
        POP     CX
        POP     AX
        RET
ShortDelay ENDP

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

CheckSpace PROC
        PUSH    AX
        PUSH    SI
        MOV     AH, 01H
        INT     16H
        JZ      CSExit
        MOV     AH, 00H
        INT     16H
        CMP     AL, 20H
        JNE     CSExit
        CMP     PartActive[0], 0
        JNE     CSExit
        MOV     SI, 1
CSLoop:
        CMP     SI, MAX_PART
        JAE     CSGo
        CMP     PartActive[SI], 0
        JNE     CSExit
        INC     SI
        JMP     CSLoop
CSGo:
        CALL    LaunchRocketRand
CSExit:
        POP     SI
        POP     AX
        RET
CheckSpace ENDP

LaunchRocketRand PROC
        PUSH    AX
        CALL    LaunchRocket
        MOV     CL, 160
        CALL    RandMod
        ADD     AL, 80
        CBW
        MOV     PartX[0], AX
        POP     AX
        RET
LaunchRocketRand ENDP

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

RandMod PROC
        PUSH    BX
        CALL    Rand
        XOR     AH, AH
        DIV     CL
        MOV     AL, AH
        POP     BX
        RET
RandMod ENDP

LaunchRocket PROC
        PUSH    AX
        PUSH    BX
        PUSH    SI
        CALL    ClearScreen
        MOV     AL, ThemeIdx
        MOV     BurstTheme, AL
        MOV     BL, AL
        XOR     BH, BH
        MOV     AL, ThemeRocketTab[BX]
        XOR     SI, SI
        MOV     PartX[SI], 160
        MOV     PartY[SI], ROCKET_START_Y
        MOV     PartColor[SI], AL
        MOV     PartActive[SI], 1
        MOV     RocketPrevY, ROCKET_START_Y
        MOV     AX, ROCKET_START_Y
        MOV     BX, 100H
        MUL     BX
        MOV     RocketPosFp, AX
        MOV     RocketVelFp, ROCKET_V0_FP
        MOV     AscentFrame, 0
        MOV     BX, 1
LRClr:
        CMP     BX, MAX_PART
        JGE     LRExit
        MOV     PartActive[BX], 0
        MOV     SI, BX
        SHL     SI, 1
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
        INC     ThemeIdx
        CMP     ThemeIdx, THEME_COUNT
        JB      LRThemeOk
        MOV     ThemeIdx, 0
LRThemeOk:
        MOV     RelaunchDly, 0
        MOV     FlashTimer, 0
        MOV     BurstHold, 0
        MOV     BurstFired, 0
        MOV     BurstY, SCREEN_H
        MOV     BurstX, 160
        MOV     TrailCnt, 0
        MOV     ParticleMode, 0
        MOV     BurstRadius, 0
        MOV     SoundMode, SOUND_ASCENT
        MOV     SoundStep, 0
        MOV     SoundTick, 0
        POP     SI
        POP     BX
        POP     AX
        RET
LaunchRocket ENDP

; one scanline of annulus at signed row BP (uses RingInnerSq/RingOuterSq, BX=radius)
DrawRingRow PROC
        PUSH    AX
        PUSH    BX
        PUSH    CX
        PUSH    SI
        PUSH    DI
        PUSH    BP
        MOV     AX, BP
        JNS     DRRDyPos
        NEG     AX
DRRDyPos:
        XOR     DX, DX
        MUL     AX
        MOV     DI, AX
        XOR     SI, SI
        MOV     BL, RingRad
        XOR     BH, BH
        MOV     SI, BX
        NEG     SI
DRRDX:
        MOV     AX, SI
        CMP     AX, BX
        JG      DRRExit
        JNS     DRRDxPos
        NEG     AX
DRRDxPos:
        XOR     DX, DX
        MUL     AX
        ADD     AX, DI
        CMP     AX, RingInnerSq
        JBE     DRRNext
        CMP     AX, RingOuterSq
        JA      DRRNext
        PUSH    AX
        PUSH    SI
        PUSH    BP
        MOV     BX, BurstY
        ADD     BX, BP
        MOV     CX, BurstX
        ADD     CX, SI
        MOV     BL, BurstTheme
        XOR     BH, BH
        MOV     AL, ThemeRocketTab[BX]
        CALL    DrawSpark
        POP     BP
        POP     SI
        POP     AX
DRRNext:
        INC     SI
        JMP     DRRDX
DRRExit:
        POP     BP
        POP     SI
        POP     DI
        POP     CX
        POP     BX
        POP     AX
        RET
DrawRingRow ENDP

; filled annulus: (R-1)^2 < dx^2+dy^2 <= R^2+R+1 (thick band, no angular gaps)
DrawRingLayer PROC
        PUSH    AX
        PUSH    BX
        PUSH    CX
        PUSH    DX
        PUSH    BP
        XOR     AX, AX
        MOV     AL, BurstRadius
        OR      AL, AL
        JZ      DRExit
        XOR     CX, CX
        MOV     RingInnerSq, CX
        CMP     AL, 1
        JE      DROuter
        DEC     AL
        XOR     AH, AH
        MUL     AX
        MOV     RingInnerSq, AX
DROuter:
        XOR     AX, AX
        MOV     AL, BurstRadius
        XOR     AH, AH
        INC     AX
        MUL     AX
        MOV     RingOuterSq, AX
        XOR     AX, AX
        MOV     AL, BurstRadius
        CBW
        MOV     BX, AX
        MOV     RingRad, AL
        MOV     BP, AX
        NEG     BP
        DEC     BP
DRDY:
        INC     BP
        MOV     AX, BP
        CMP     AX, BX
        JG      DRExit
        CALL    DrawRingRow
        JMP     DRDY
DRExit:
        POP     BP
        POP     DX
        POP     CX
        POP     BX
        POP     AX
        RET
DrawRingLayer ENDP

; redraw rings 1..BurstRadius each burst frame (rings stay bright on screen)
DrawBloomRedraw PROC
        PUSH    AX
        PUSH    BX
        MOV     BL, BurstRadius
        CMP     BL, 0
        JE      DBRDone
        MOV     BH, 1
DBRDraw:
        CMP     BH, BL
        JA      DBRDone
        MOV     AL, BH
        MOV     BurstRadius, AL
        CALL    DrawRingLayer
        INC     BH
        JMP     DBRDraw
DBRDone:
        MOV     BurstRadius, BL
        POP     BX
        POP     AX
        RET
DrawBloomRedraw ENDP

; 5x5 theme-colored block at burst center
DrawBurstDiscFill PROC
        PUSH    AX
        PUSH    BX
        PUSH    CX
        PUSH    SI
        PUSH    DI
        MOV     BL, BurstTheme
        XOR     BH, BH
        MOV     DH, ThemeRocketTab[BX]
        MOV     DI, -2
BDFFY:
        CMP     DI, 2
        JG      BDFExit
        MOV     SI, -2
BDFFX:
        CMP     SI, 2
        JG      BDFYNext
        MOV     BX, BurstY
        ADD     BX, DI
        MOV     CX, BurstX
        ADD     CX, SI
        MOV     AL, DH
        CALL    DrawSpark
        INC     SI
        JMP     BDFFX
BDFYNext:
        INC     DI
        JMP     BDFFY
BDFExit:
        POP     DI
        POP     SI
        POP     CX
        POP     BX
        POP     AX
        RET
DrawBurstDiscFill ENDP

; solid center only (rings drawn once by DrawParticleBurst)
DrawBurstCore PROC
        CALL    DrawBurstDiscFill
        RET
DrawBurstCore ENDP

; apex burst -> pygame-style particle spray
TriggerBurst PROC
        PUSH    AX
        PUSH    BX
        PUSH    CX
        PUSH    SI
        PUSH    DI
        XOR     SI, SI
        MOV     AX, PartX[SI]
        MOV     BurstX, AX
        MOV     AX, PartY[SI]
        MOV     BurstY, AX
        MOV     BurstFired, 1
        MOV     ParticleMode, 1
        MOV     PartActive[0], 0
        MOV     FlashTimer, 2
        MOV     SI, 1
TBClr:
        CMP     SI, MAX_PART
        JGE     TBSpawn
        MOV     PartActive[SI], 0
        MOV     BYTE PTR PartLife[SI], 0
        INC     SI
        JMP     TBClr
TBSpawn:
        CALL    SpawnPyBurst
        MOV     SI, 1
TBSpread:
        CMP     SI, MAX_PART
        JGE     TBSpreadDone
        CMP     PartActive[SI], PART_BURST
        JNE     TBSpreadNext
        CALL    UpdateBurstPart
TBSpreadNext:
        INC     SI
        JMP     TBSpread
TBSpreadDone:
        MOV     BurstHold, 80
        MOV     SoundMode, SOUND_VICTORY
        MOV     SoundStep, 0
        MOV     SoundTick, 0
        POP     DI
        POP     SI
        POP     CX
        POP     BX
        POP     AX
        RET
TriggerBurst ENDP

FindFreeSlot PROC
        PUSH    BX
        MOV     BX, 1
FFSLoop:
        CMP     BX, MAX_PART
        JGE     FFSFail
        CMP     PartActive[BX], 0
        JE      FFSOk
        INC     BX
        JMP     FFSLoop
FFSFail:
        MOV     BX, 0FFFFH
FFSOk:
        MOV     AX, BX
        POP     BX
        RET
FindFreeSlot ENDP

; add one burst particle from rocket slot 0; CF=1 if no free slot
AddBurstParticle PROC
        PUSH    AX
        PUSH    BX
        PUSH    CX
        PUSH    DI
        CALL    FindFreeSlot
        CMP     AX, 0FFFFH
        JNE     ABPStart
        STC
        JMP     ABPDone
ABPStart:
        MOV     DI, AX
        MOV     BX, DI
        SHL     BX, 1
        MOV     AX, BurstX
        MOV     PartX[BX], AX
        MOV     AX, BurstY
        MOV     PartY[BX], AX
        MOV     AL, BurstIdx
        MOV     PartBurstIdx[DI], AL
        MOV     BL, AL
        XOR     BH, BH
        MOV     AL, BurstTabVX[BX]
        CALL    SetDirVel
        MOV     WORD PTR PartVelXFp[BX], 0
        MOV     WORD PTR PartVelYFp[BX], 0
        MOV     AL, PartBurstIdx[DI]
        MOV     BL, AL
        XOR     BH, BH
        MOV     AL, BurstColors[BX]
        MOV     PartColor[DI], AL
        MOV     BYTE PTR PartLife[DI], 110
        MOV     PartActive[DI], 2
        CLC
ABPDone:
        POP     DI
        POP     CX
        POP     BX
        POP     AX
        RET
AddBurstParticle ENDP

; erase vertical ascent trail + column below burst
ClearAscentCol PROC
        PUSH    AX
        PUSH    BX
        PUSH    CX
        XOR     BX, BX
ClearUpY:
        MOV     AX, BurstY
        SUB     AX, 3
        CMP     BX, AX
        JAE     ClearDnY
        MOV     CX, 154
ClearUpX:
        CMP     CX, 166
        JA      ClearUpNext
        PUSH    AX
        PUSH    BX
        PUSH    CX
        XOR     AX, AX
        CALL    PutPixel
        POP     CX
        POP     BX
        POP     AX
        INC     CX
        JMP     ClearUpX
ClearUpNext:
        INC     BX
        JMP     ClearUpY
ClearDnY:
        MOV     BX, BurstY
        ADD     BX, 42
        MOV     AX, SCREEN_H
ClearDnLoop:
        CMP     BX, AX
        JAE     CCExit
        MOV     CX, 154
ClearDnX:
        CMP     CX, 166
        JA      ClearDnNext
        PUSH    AX
        PUSH    BX
        PUSH    CX
        XOR     AX, AX
        CALL    PutPixel
        POP     CX
        POP     BX
        POP     AX
        INC     CX
        JMP     ClearDnX
ClearDnNext:
        INC     BX
        JMP     ClearDnLoop
CCExit:
        POP     CX
        POP     BX
        POP     AX
        RET
ClearAscentCol ENDP

; white flash at burst point (uses BurstX/BurstY)
DrawBurstFlash PROC
        PUSH    AX
        PUSH    BX
        PUSH    CX
        PUSH    DX
        PUSH    SI
        PUSH    DI
        MOV     BL, BurstTheme
        XOR     BH, BH
        MOV     DH, ThemeRocketTab[BX]
        MOV     BX, BurstY
        MOV     CX, BurstX
        MOV     SI, -3
BFYLoop:
        CMP     SI, 3
        JG      BFExit
        MOV     DI, -3
BFXLoop:
        CMP     DI, 3
        JG      BFYNext
        PUSH    AX
        PUSH    BX
        PUSH    CX
        PUSH    SI
        PUSH    DI
        MOV     AX, BX
        ADD     AX, SI
        MOV     BX, AX
        MOV     AX, CX
        ADD     AX, DI
        MOV     CX, AX
        MOV     AL, DH
        CALL    PutPixel
        POP     DI
        POP     SI
        POP     CX
        POP     BX
        POP     AX
        INC     DI
        JMP     BFXLoop
BFYNext:
        INC     SI
        JMP     BFYLoop
BFExit:
        POP     DI
        POP     SI
        POP     DX
        POP     CX
        POP     BX
        POP     AX
        RET
DrawBurstFlash ENDP

; AL=signed dir(-4..4), BX=speed_fp -> AX=velocity_fp
MulDirSpeed PROC
        PUSH    BX
        PUSH    DX
        MOV     DL, AL
        MOV     AL, DL
        JNS     MDAbs
        NEG     AL
MDAbs:
        XOR     AH, AH
        MUL     BX
        MOV     CL, 2
        SHR     AX, CL
        CMP     DL, 80H
        JAE     MDNeg
        JMP     MDOut
MDNeg:
        NEG     AX
MDOut:
        POP     DX
        POP     BX
        RET
MulDirSpeed ENDP

; CX=scale, AX=8.8 velocity -> AX * scale / 16
ApplySpeedScale PROC
        PUSH    BX
        MOV     BX, CX
        IMUL    BX
        MOV     CL, SPD_SCALE_DIV
        SAR     AX, CL
        POP     BX
        RET
ApplySpeedScale ENDP

; 8.8 velocity + integer pixel pos (pygame: vy+=0.12, vx*=0.98)
UpdateBurstPart PROC
        PUSH    AX
        PUSH    BX
        PUSH    CX
        PUSH    DX
        MOV     BX, SI
        SHL     BX, 1
        MOV     AX, PartVelYFp[BX]
        ADD     AX, GRAVITY_FP
        MOV     PartVelYFp[BX], AX
        MOV     AX, PartVelXFp[BX]
        MOV     CL, DRAG_SHIFT
        SAR     AX, CL
        SUB     PartVelXFp[BX], AX
        MOV     AX, PartVelXFp[BX]
        ADD     PartXFp[BX], AX
        MOV     AX, PartVelYFp[BX]
        ADD     PartYFp[BX], AX
        MOV     AX, PartXFp[BX]
        MOV     CL, 8
        SAR     AX, CL
        ADD     PartX[BX], AX
        MOV     AX, PartXFp[BX]
        AND     AX, 0FFH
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

; AL=1 if any PART_BURST slot active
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

; PY_PART_CNT particles in slots 1..N; BP=counter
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

; AL = random color from current BurstTheme palette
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

; DI=slot 1..N: center spawn + PyDir uniform ring + random life
SPBAddOne PROC
        PUSH    AX
        PUSH    BX
        PUSH    CX
        PUSH    SI
        MOV     BX, DI
        DEC     BX
        MOV     SI, DI
        SHL     SI, 1
        MOV     AX, BurstX
        MOV     PartX[SI], AX
        MOV     AX, BurstY
        MOV     PartY[SI], AX
        MOV     WORD PTR PartXFp[SI], 0
        MOV     WORD PTR PartYFp[SI], 0
        MOV     CL, SPD_SCALE_RNG
        CALL    RandMod
        ADD     AL, SPD_SCALE_MIN
        CBW
        PUSH    AX
        MOV     BX, DI
        DEC     BX
        MOV     AL, PyDirVX[BX]
        CBW
        MOV     BX, PY_SPEED_MUL
        IMUL    BX
        POP     CX
        PUSH    CX
        CALL    ApplySpeedScale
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
        CALL    ApplySpeedScale
        MOV     SI, DI
        SHL     SI, 1
        MOV     PartVelYFp[SI], AX
        MOV     CL, LIFE_RNG
        CALL    RandMod
        ADD     AL, LIFE_MIN
        MOV     PartLife[DI], AL
        CALL    PickThemeColor
        MOV     PartColor[DI], AL
        MOV     CL, 3
        CALL    RandMod
        INC     AL
        MOV     PartSize[DI], AL
        MOV     BYTE PTR PartActive[DI], PART_BURST
        INC     DI
        POP     SI
        POP     CX
        POP     BX
        POP     AX
        RET
SPBAddOne ENDP

MoveY PROC
        PUSH    BX
        MOV     BL, AL
        CMP     BL, 80H
        JAE     MYNeg
        XOR     AH, AH
        ADD     PartY[SI], AX
        JMP     MYDone
MYNeg:
        NEG     BL
        XOR     BH, BH
        SUB     PartY[SI], BX
        JC      MYZero
        JMP     MYDone
MYZero:
        MOV     PartY[SI], 0
MYDone:
        POP     BX
        RET
MoveY ENDP

MoveX PROC
        PUSH    BX
        MOV     BL, AL
        CMP     BL, 80H
        JAE     MXNeg
        XOR     AH, AH
        ADD     PartX[SI], AX
        JMP     MXDone
MXNeg:
        NEG     BL
        XOR     BH, BH
        SUB     PartX[SI], BX
MXDone:
        POP     BX
        RET
MoveX ENDP

; AL = direction tab -> velocity -1/0/1 in AL
SetDirVel PROC
        CMP     AL, 0
        JE      SDVZero
        CMP     AL, 80H
        JAE     SDVNeg
        MOV     AL, 1
        RET
SDVNeg:
        MOV     AL, 0FFH
        RET
SDVZero:
        XOR     AL, AL
        RET
SetDirVel ENDP

; AL = signed direction byte, multiply by BurstRadius -> AX
ScaleSigned PROC
        PUSH    BX
        MOV     BL, BurstRadius
        XOR     BH, BH
        XOR     AH, AH
        CMP     AL, 80H
        JAE     SSNeg
        MUL     BL
        JMP     SSDone
SSNeg:
        NEG     AL
        MUL     BL
        NEG     AX
SSDone:
        POP     BX
        RET
ScaleSigned ENDP

; SI = particle slot: set PartX/Y from burst center + tab * BurstRadius
ApplyBurstPos PROC
        PUSH    BX
        MOV     BL, PartBurstIdx[SI]
        XOR     BH, BH
        PUSH    BX
        MOV     AL, BurstTabVX[BX]
        CALL    ScaleSigned
        ADD     AX, BurstX
        MOV     BX, SI
        SHL     BX, 1
        MOV     PartX[BX], AX
        POP     BX
        PUSH    BX
        MOV     AL, BurstTabVY[BX]
        CALL    ScaleSigned
        ADD     AX, BurstY
        MOV     BX, SI
        SHL     BX, 1
        MOV     PartY[BX], AX
        POP     BX
        POP     BX
        RET
ApplyBurstPos ENDP

SyncBurstPositions PROC
        PUSH    SI
        MOV     SI, 1
SBPLoop:
        CMP     SI, MAX_PART
        JGE     SBPExit
        CMP     PartActive[SI], 2
        JNE     SBPNext
        CALL    ApplyBurstPos
SBPNext:
        INC     SI
        JMP     SBPLoop
SBPExit:
        POP     SI
        RET
SyncBurstPositions ENDP

UpdateBurstRadius PROC
        CMP     BurstHold, 0
        JE      UBRDone
        CMP     BurstRadius, BURST_RADIUS_MAX
        JAE     UBRDone
        CMP     BurstExpandDly, 0
        JE      UBRInc
        DEC     BurstExpandDly
        JMP     UBRDone
UBRInc:
        MOV     BurstExpandDly, 2
        INC     BurstRadius
        CALL    DrawRingLayer
UBRDone:
        RET
UpdateBurstRadius ENDP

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
        DEC     BYTE PTR PartLife[SI]
        JMP     UPNext
UPRocket:
        CMP     BurstFired, 0
        JNE     UPNext
        CALL    UpdateRocketAscent
        JMP     UPNext
UPDeactivate:
        MOV     PartActive[SI], 0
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
        JL      UPExit
        CALL    TriggerBurst
        JMP     UPExit
UpdateParticles ENDP

; reset ParticleMode when burst particles all gone
CheckBurstDone PROC
        CMP     ParticleMode, 0
        JE      CBDExit
        CALL    HasBurstParticles
        CMP     AL, 0
        JNE     CBDExit
        MOV     ParticleMode, 0
CBDExit:
        RET
CheckBurstDone ENDP

; when all particles gone, wait then relaunch single rocket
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
