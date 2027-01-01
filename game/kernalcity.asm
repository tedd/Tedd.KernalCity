; Kernal City - a first-person city game for the Commodore 64.
;
; A character mode raycaster (extended colour mode) draws the city and the beach; people, cars and pickups are
; sprites. Joystick in port 2: turn, walk / drive, fire. SPACE: take a car (also one with a driver) or get out.
; The goal: collect the eight cases, then escape with the boat at the beach. Crimes give heat: the police come
; on foot and by car. The music (two SID voices) changes to a chase tune while there is heat.
;
; Build: ./build.sh (see ../AGENTS.md). It runs gen.py (writes tables.inc, city.inc, data.inc, defs.inc),
;        assembles this file and writes the media files to ../release.

        .target c64
        .include "defs.inc"

SCREEN  = $0400
COLOR   = $d800
SPRITES = $3000            ; sprite shapes: pointer $c0 + shape number
CHARSET = $3800
MAP     = $a000            ; 32 rows, 256 bytes apart: cell (x, y) at MAP + y*256 + x
HORIZON = 80
SPRPTR  = SCREEN+$3f8

T_PED     = 1
T_GANG    = 2
T_POLICE  = 3
T_PARKED  = 4
T_TRAFFIC = 5
T_CASE    = 6
T_MEDKIT  = 7
T_POLCAR  = 8
T_BOAT    = 9
W_SEA     = 14             ; wall type of the sea: drawn from the horizon down
SAND      = 7              ; floor colour of the beach

; ---------------------------------------------------------------------------------------------- zero page
pxs     = $10              ; player x: sub, fraction, cell
pxf     = $11
pxc     = $12
pys     = $13
pyf     = $14
pyc     = $15
pa      = $16              ; view angle, 256 per circle, 0 = east, clockwise
col     = $17
dxl     = $18
dxh     = $19
dyl     = $1a
dyh     = $1b
sxl     = $1c
sxh     = $1d
syl     = $1e
syh     = $1f
mrow    = $20              ; pointer to a map row (low byte always 0)
tmp     = $22
tmp2    = $23
wtype   = $24
ytop    = $25
ybot    = $26
rt      = $27
pt      = $28
rb      = $29
pb      = $2a
r0      = $2b
r1      = $2c
wch     = $2d
wcl     = $2e
cp      = $2f              ; general pointer (2)
xp      = $32              ; multiplier pointers of the renderer (4 sets of 4)
xn      = $3a
yp      = $42
yn      = $4a
ticks   = $52              ; 1/50 s, counted by the interrupt
lastt   = $53
dt      = $54              ; ticks since the previous game frame
joy     = $55              ; bit 0 up, 1 down, 2 left, 3 right, 4 fire (1 = active)
joyold  = $56
keys    = $57              ; bit 0 space
keysold = $58
incar   = $59
spd     = $5a              ; car speed, signed
hp      = $5b
heat    = $5c
cases   = $5d              ; cases still to collect
mp      = $5e              ; multiplier pointers of the game code (8)
mc      = $66
msign   = $67
vl      = $68              ; multiplicand of mul16s8
vh      = $69
p0      = $6a
rl      = $6b              ; result
rh      = $6c
ei      = $6d              ; entity index
edxl    = $6e              ; entity position relative to the player (8.8)
edxh    = $6f
edyl    = $70
edyh    = $71
adxl    = $72              ; and the absolute values
adxh    = $73
adyl    = $74
adyh    = $75
zl      = $76              ; depth and lateral position in view space
zh      = $77
lxl     = $78
lxh     = $79
logz    = $7a
wasvis  = $7b
amount  = $7c
sprn    = $7d              ; next free sprite
s_en    = $7e              ; shadows of $d015, $d010, $d017, $d01d
s_msb   = $7f
s_exp   = $80
spx_l   = $81              ; sprite to set: centre x (signed 16), top y, half width, shape, colour
spx_h   = $82
spy     = $83
sphw    = $84
spshape = $85
spcol   = $86
spexp   = $87
shoot   = $88              ; 1 while a shot looks for its target
rnd     = $89
guncd   = $8a              ; ticks until the next shot
gunfl   = $8b              ; ticks the muzzle flash stays
hurtcd  = $8c
flash   = $8d              ; border flash colour timer
msgt    = $8e              ; ticks the message stays
heatl   = $8f              ; heat decay timer (16 bit)
heath   = $90
npolice = $91
nearcar = $92              ; entity index + 1 of a parked car in reach
ncase   = $93              ; entity index + 1 of the nearest case
ncdist  = $94              ; and its distance (cells, manhattan)
compass = $95              ; 0 ahead, 1 right, 2 behind, 3 left
fcount  = $96              ; frames in this second
fps     = $97
fpst    = $98
hudt    = $99
ingame  = $9a
sfx1    = $9b              ; ticks until voice 1 / voice 3 are released
sfx3    = $9c
txtor   = $9d
mdl     = $9e              ; movement of the player in this frame (signed 16)
mdh     = $9f
state   = $a0              ; 0 playing, 1 dead, 2 won
cashb   = $a1              ; cash, 3 bytes BCD, high first
frozen  = $a4
tgt     = $a5
besti   = $a6
bestl   = $a7
carcol  = $a8
mvang   = $a9
tmp3    = $aa
tmp4    = $ab
zone    = $ac              ; floor colour of the place of the player: 11 road, 7 sand (the beach)
curtune = $ad              ; the tune that plays: 0 the city, 1 the chase, $ff none
muson   = $ae
mtick   = $af              ; ticks until the next step of the music
mtempo  = $b0
mdur    = $b1              ; steps until the next note: voice 1 at +0, voice 2 at +2
mptr    = $b4              ; stream pointers: voice 1 at +0, voice 2 at +2
sfreq   = $b8              ; effect on voice 3: frequency (high byte) and its change for each tick
sswp    = $b9
mnote   = $ba
mx      = $bb
v3m     = $bc              ; what voice 3 does without an effect: 0 nothing, 1 the siren, 2 the engine

* = $0801
        .byte $0b,$08,$0a,$00,$9e,$32,$30,$36,$34,$00,$00,$00     ; 10 SYS 2064
* = $0810
start:
        sei
        cld
        ldx #$ff
        txs
        jsr sysinit
        cli
restart:
        jsr title
        jsr gameinit
mainloop:
        jsr control
        jsr render
        jsr entities
        jsr sprites
        jsr hud
frame_done:
        inc fcount
        lda state
        beq mainloop
        jsr gameover
        jmp restart

; ============================================================================================== system
sysinit:
        ; the font -> codes 64..127, inverted -> 192..255 (the status rows). All RAM + I/O.
        ldx #0
-:      lda font,x
        sta CHARSET+$200,x
        eor #$ff
        sta CHARSET+$600,x
        lda font+$100,x
        sta CHARSET+$300,x
        eor #$ff
        sta CHARSET+$700,x
        inx
        bne -
        lda #$35
        sta $01
        ldx #0
        txa
-:      sta CHARSET+$400,x
        sta CHARSET+$500,x
        inx
        bne -
-:      lda chardata,x
        sta CHARSET,x
        lda chardata+$100,x
        sta CHARSET+$100,x
        inx
        bne -
        ; sprite shapes
        lda #<spritedata
        sta cp
        lda #>spritedata
        sta cp+1
        lda #<SPRITES
        sta mrow
        lda #>SPRITES
        sta mrow+1
        ldx #(NSHAPES+3)/4
        ldy #0
-:      lda (cp),y
        sta (mrow),y
        iny
        bne -
        inc cp+1
        inc mrow+1
        dex
        bne -
        ; multiplier pointers: high bytes
        ldx #0
-:      lda #>sq1lo
        sta xp+1,x
        lda #>sq2lo
        sta xp+3,x
        lda #>sq1hi
        sta xp+5,x
        lda #>sq2hi
        sta xp+7,x
        txa
        clc
        adc #8
        tax
        cpx #32
        bne -
        lda #>sq1lo
        sta mp+1
        lda #>sq2lo
        sta mp+3
        lda #>sq1hi
        sta mp+5
        lda #>sq2hi
        sta mp+7
        ; interrupts: raster only
        lda #$7f
        sta $dc0d
        sta $dd0d
        lda $dc0d
        lda $dd0d
        lda #$ff
        sta $dc02
        sta $dc00
        lda #0
        sta $dc03
        lda #<irq
        sta $fffe
        lda #>irq
        sta $ffff
        lda #<nmi
        sta $fffa
        lda #>nmi
        sta $fffb
        lda #0
        sta ingame
        sta ticks
        sta sfx3
        sta muson
        sta flash
        sta $d015
        lda #$1b
        sta $d011
        lda #250
        sta $d012
        lda #1
        sta $d01a
        sta $d019
        ; sound
        ldx #24
        lda #0
-:      sta $d400,x
        dex
        bpl -
        lda #15
        sta $d418
        lda #$ff
        sta curtune
        lda #$a7
        sta rnd
        rts

; ---------------------------------------------------------------------------------------------- interrupt
; Line 250: start of a frame (extended colour mode for the view). Line 210: the status rows (normal text,
; sprites behind the characters).
irq:
        pha
        lda ingame
        beq irq_tick
        lda $d012
        cmp #230
        bcs irq_bottom
        lda #$1b
        sta $d011
        lda #0
        sta $d021
        lda #$ff
        sta $d01b
        lda #250
        sta $d012
        bne irq_end
irq_bottom:
        lda #$5b
        sta $d011
        lda #6
        sta $d021
        lda #0
        sta $d01b
        lda #210
        sta $d012
irq_tick:
        inc ticks
        cld                     ; the main program can be in decimal mode (addcash)
        txa
        pha
        tya
        pha
        jsr sound
        pla
        tay
        pla
        tax
        lda flash
        beq +
        dec flash
        bne +
        lda #0
        sta $d020
+:
irq_end:
        lda #1
        sta $d019
        pla
nmi:    rti

; ---------------------------------------------------------------------------------------------- random
random:
        lda rnd
        asl
        bcc +
        eor #$1d
+:      sta rnd
        eor ticks
        rts

; ---------------------------------------------------------------------------------------------- text
; Prints at A (low) / Y (high): row, column, text, 0. Characters are or-ed with txtor.
print:
        sta cp
        sty cp+1
        ldy #0
        lda (cp),y
        tax
        iny
        lda (cp),y
        clc
        adc rowlo,x
        sta mrow
        lda rowhi,x
        adc #0
        sta mrow+1
        clc
        lda cp
        adc #2
        sta cp
        bcc +
        inc cp+1
+:      ldy #0
-:      lda (cp),y
        beq +
        cmp #$40
        bcc pr1
        and #$3f
pr1:    ora txtor
        sta (mrow),y
        iny
        bne -
+:      lda #0
        sta mrow
        rts

; ============================================================================================== title
title:
        lda #0
        sta ingame
        sta $d015
        sta $d020
        sta $d021
        jsr tune                ; A = 0: the city tune
        lda #$40                ; the own font is at the codes 64..127 (the character ROM is not used)
        sta txtor
        lda #$1b
        sta $d011
        lda #$c8
        sta $d016
        lda #$1e
        sta $d018
        ldx #0
-:      lda #$60
        sta SCREEN,x
        sta SCREEN+$100,x
        sta SCREEN+$200,x
        sta SCREEN+$2e8,x
        lda #15
        sta COLOR,x
        sta COLOR+$100,x
        sta COLOR+$200,x
        sta COLOR+$2e8,x
        inx
        bne -
        ldx #39
-:      lda #7
        sta COLOR+3*40,x
        lda #3
        sta COLOR+20*40,x
        dex
        bpl -
        ldx #0
-:      lda titletab,x
        ldy titletab+1,x
        beq +
        stx tmp4
        jsr print
        ldx tmp4
        inx
        inx
        bne -
+:      jsr waitfire
        rts

waitfire:
-:      jsr readjoy
        lda joy
        and #$10
        bne -
-:      jsr random
        jsr readjoy
        lda joy
        and #$10
        beq -
        rts

titletab:
        .word t1, t2, t3, t4, t5, t6, t7, t8, 0
t1:     .byte 3, 13
        .text "KERNAL CITY"
        .byte 0
t2:     .byte 6, 4
        .text "EIGHT CASES OF CASH ARE HIDDEN"
        .byte 0
t3:     .byte 7, 4
        .text "IN THE CITY AND ON THE BEACH."
        .byte 0
t4:     .byte 9, 4
        .text "TAKE THEM ALL, THEN ESCAPE WITH"
        .byte 0
t5:     .byte 10, 4
        .text "THE BOAT. GANG AND POLICE SHOOT."
        .byte 0
t6:     .byte 13, 4
        .text "JOYSTICK PORT 2: MOVE AND FIRE"
        .byte 0
t7:     .byte 14, 4
        .text "SPACE: TAKE A CAR / GET OUT"
        .byte 0
t8:     .byte 20, 12
        .text "PRESS FIRE TO START"
        .byte 0

; ---------------------------------------------------------------------------------------------- game over
gameover:
        lda state
        cmp #2
        beq +
        jsr musoff              ; dead: silence. After the escape the music plays on.
+:      lda #$c0
        sta txtor
        lda state
        cmp #2
        beq +
        lda #<msg_dead
        ldy #>msg_dead
        bne go1
+:      lda #<msg_won
        ldy #>msg_won
go1:    jsr print
        ; a short pause, then fire
        lda ticks
        clc
        adc #60
-:      cmp ticks
        bne -
        jsr waitfire
        rts

; ============================================================================================== new game
gameinit:
        sei
        ; the map: 32 x 32 into rows of 256
        lda #<citydata
        sta cp
        lda #>citydata
        sta cp+1
        lda #>MAP
        sta mrow+1
        lda #0
        sta mrow
        ldx #32
maprow: ldy #31
-:      lda (cp),y
        sta (mrow),y
        dey
        bpl -
        clc
        lda cp
        adc #32
        sta cp
        bcc +
        inc cp+1
+:      inc mrow+1
        dex
        bne maprow
        ; entities
        ldx #NENT-1
-:      lda ini_type,x
        sta etype,x
        lda ini_x,x
        sta exh,x
        lda ini_y,x
        sta eyh,x
        lda #$80
        sta exl,x
        sta eyl,x
        lda ini_col,x
        sta ecol,x
        lda ini_hp,x
        sta ehp,x
        txa
        and #3
        sta edir,x
        lda #0
        sta evis,x
        lda #40
        sta etim,x
        dex
        bpl -
        ; screen: sky above the horizon, road below, the status panel
        ldx #0
-:      lda #0
        sta SCREEN,x
        sta SCREEN+200,x
        lda #64
        sta SCREEN+400,x
        sta SCREEN+600,x
        lda #$e0
        sta SCREEN+800,x
        lda #12
        sta COLOR+800,x
        inx
        cpx #200
        bne -
        ldx #39
-:      lda #10
        sta prevrt,x
        sta prevfs,x
        sta prevbt,x
        sta prevbb,x
        lda #0
        sta prevch,x
        sta prevyt,x
        sta prevyb,x
        lda #11
        sta COLOR+800,x
        dex
        bpl -
        lda #$c0
        sta txtor
        lda #<hud1
        ldy #>hud1
        jsr print
        lda #<hud2
        ldy #>hud2
        jsr print
        lda #<hud4
        ldy #>hud4
        jsr print
        ; video
        lda #$1e
        sta $d018
        lda #$c8
        sta $d016
        lda #0
        sta $d020
        sta $d015
        sta $d017
        sta $d01d
        sta $d010
        lda #$ff
        sta $d01c          ; all sprites multicolour
        lda #10
        sta $d025          ; skin, tail lights
        lda #0
        sta $d026
        lda #6
        sta $d021          ; sky
        lda #11
        sta $d022          ; road
        lda #7
        sta $d023          ; lit windows
        lda #0
        sta $d024          ; dark windows, mortar
        ; state
        lda #2
        sta pxc
        sta pyc
        lda #$80
        sta pxf
        sta pyf
        lda #0
        sta pxs
        sta pys
        sta pa
        sta incar
        sta spd
        sta heat
        sta heatl
        sta heath
        sta zone
        sta state
        sta cashb
        sta cashb+1
        sta cashb+2
        lda #40
        sta guncd               ; the fire button that started the game does not shoot
        lda #0
        sta gunfl
        sta hurtcd
        sta msgt
        sta fcount
        sta fps
        sta hudt
        sta joyold
        sta keysold
        sta nearcar
        sta ncase
        sta compass
        sta shoot
        lda #100
        sta hp
        lda #NCASES
        sta cases
        lda ticks
        sta lastt
        sta fpst
        lda #1
        sta ingame
        lda #<msg_go
        ldy #>msg_go
        jsr message
        cli
        rts

; ============================================================================================== control
readjoy:
        lda #$ff
        sta $dc00
        lda $dc00
        eor #$ff
        and #$1f
        sta joy
        lda #$7f
        sta $dc00
        lda $dc01
        and #$10
        beq +
        lda #0
        beq rj1
+:      lda #1
rj1:    sta keys
        lda #$ff
        sta $dc00
        rts

control:
        ; time since the previous frame
        lda ticks
        tax
        sec
        sbc lastt
        stx lastt
        cmp #0
        bne +
        lda #1
+:      cmp #7
        bcc +
        lda #6
+:      sta dt
        ; timers
        lda guncd
        sec
        sbc dt
        bcs +
        lda #0
+:      sta guncd
        lda gunfl
        sec
        sbc dt
        bcs +
        lda #0
+:      sta gunfl
        lda hurtcd
        sec
        sbc dt
        bcs +
        lda #0
+:      sta hurtcd
        lda msgt
        beq +
        sec
        sbc dt
        bcs ct1
        lda #0
ct1:    sta msgt
        bne +
        jsr clearmsg
+:      ; frames per second
        lda ticks
        sec
        sbc fpst
        cmp #50
        bcc +
        lda ticks
        sta fpst
        lda fcount
        sta fps
        lda #0
        sta fcount
+:      ; heat goes down with time
        lda heat
        beq +
        clc
        lda heatl
        adc dt
        sta heatl
        bcc +
        inc heath
        lda heath
        cmp #3
        bcc +
        lda #0
        sta heath
        dec heat
+:      ; the music follows the heat
        lda heat
        beq +
        lda #1
+:      jsr tune
        ; the beach has sand in place of the road
        ldx #11
        lda pxc
        cmp #BEACH
        bcc +
        ldx #SAND
+:      cpx zone
        beq zn1
        stx zone
        stx $d022
        cpx #SAND
        bne zn1
        lda #<msg_beach
        ldy #>msg_beach
        jsr message
zn1:    lda joy
        sta joyold
        lda keys
        sta keysold
        jsr readjoy

        ; SPACE: into or out of a car
        lda keys
        beq nospace
        lda keysold
        bne nospace
        jsr usecar
nospace:
        ; fire
        lda joy
        and #$10
        beq nofire
        lda incar
        bne nofire
        lda guncd
        bne nofire
        lda #14
        sta guncd
        lda #5
        sta gunfl
        lda #1
        sta shoot
        jsr sfx_gun
nofire:
        lda incar
        beq onfoot
        jmp driving

onfoot:
        ; turn
        lda dt
        asl
        sta tmp
        lda joy
        and #4
        beq +
        sec
        lda pa
        sbc tmp
        sta pa
+:      lda joy
        and #8
        beq +
        clc
        lda pa
        adc tmp
        sta pa
+:      ; walk
        lda joy
        and #3
        bne +
        rts
+:      and #1
        beq back
        lda pa
        sta mvang
        ldx dt
        lda walktab,x
        bne domove
back:   lda pa
        eor #$80
        sta mvang
        ldx dt
        lda backtab,x
domove: sta amount
        jmp moveplayer

walktab: .byte 0, 26, 52, 78, 104, 130, 156
backtab: .byte 0, 16, 32, 48, 64, 80, 96

driving:
        ; accelerate, brake
        lda joy
        and #1
        beq +
        clc
        lda spd
        adc dt
        adc dt
        bvs dr0
        cmp #88
        bmi dr1
dr0:    lda #88
dr1:    sta spd
        jmp dturn
+:      lda joy
        and #2
        beq +
        sec
        lda spd
        sbc dt
        sbc dt
        sbc dt
        bvs dr2
        cmp #$e0                ; -32
        bpl dr3
dr2:    lda #$e0
dr3:    sta spd
        jmp dturn
+:      ; friction
        lda spd
        beq dturn
        bmi +
        sec
        sbc dt
        bpl dr4
        lda #0
dr4:    sta spd
        jmp dturn
+:      clc
        adc dt
        bmi dr5
        lda #0
dr5:    sta spd
dturn:  ; turn only while the car moves
        lda spd
        bpl +
        eor #$ff
        clc
        adc #1
+:      sta tmp2                ; |speed|
        cmp #6
        bcc dmove
        lda dt
        asl
        sta tmp
        lda joy
        and #4
        beq +
        sec
        lda pa
        sbc tmp
        sta pa
+:      lda joy
        and #8
        beq dmove
        clc
        lda pa
        adc tmp
        sta pa
dmove:  lda tmp2                ; (the interrupt makes the engine sound from spd)
        bne +
        rts
+:      ; amount = |speed| * dt, at most 255
        ldx dt
        lda #0
        clc
-:      adc tmp2
        bcs dr6
        dex
        bne -
        beq dr7
dr6:    lda #255
dr7:    sta amount
        lda pa
        ldx spd
        bpl +
        eor #$80
+:      sta mvang
        ; fall through

; Moves the player by amount (1/65536 cell * 127) in direction mvang, with wall collision.
moveplayer:
        ; x
        ldx mvang
        lda cos127,x
        ldy amount
        jsr smul8
        lda rl
        sta mdl
        lda rh
        sta mdh
        clc
        lda pxs
        adc mdl
        sta tmp
        lda pxf
        adc mdh
        sta tmp2
        lda mdh
        bmi mpxn
        lda pxc
        adc #0
        sta tmp3
        clc
        lda tmp2
        adc #$38
        lda tmp3
        adc #0
        jmp mpx1
mpxn:   lda pxc
        adc #$ff
        sta tmp3
        sec
        lda tmp2
        sbc #$38
        lda tmp3
        sbc #0
mpx1:   tay                     ; the cell at the front of the player
        lda pyc
        ora #>MAP
        sta mrow+1
        lda (mrow),y
        bne mpxblock
        lda tmp
        sta pxs
        lda tmp2
        sta pxf
        lda tmp3
        sta pxc
        jmp mpy
mpxblock:
        jsr crash
mpy:    ldx mvang
        lda sin127,x
        ldy amount
        jsr smul8
        clc
        lda pys
        adc rl
        sta tmp
        lda pyf
        adc rh
        sta tmp2
        lda rh
        bmi mpyn
        lda pyc
        adc #0
        sta tmp3
        clc
        lda tmp2
        adc #$38
        lda tmp3
        adc #0
        jmp mpy1
mpyn:   lda pyc
        adc #$ff
        sta tmp3
        sec
        lda tmp2
        sbc #$38
        lda tmp3
        sbc #0
mpy1:   ora #>MAP
        sta mrow+1
        ldy pxc
        lda (mrow),y
        bne mpyblock
        lda tmp
        sta pys
        lda tmp2
        sta pyf
        lda tmp3
        sta pyc
        rts
mpyblock:
crash:  lda incar
        beq +
        lda spd
        bpl cr1
        eor #$ff
        clc
        adc #1
cr1:    cmp #40
        bcc cr2
        jsr sfx_hurt
cr2:    lda spd
        cmp #$80
        ror
        cmp #$80
        ror
        sta spd
+:      rts

; SPACE was pressed.
usecar:
        lda incar
        bne leavecar
        ldx nearcar
        bne +
        rts
+:      dex
        lda etype,x
        pha
        lda #0
        sta etype,x
        sta spd
        lda ecol,x
        sta carcol
        lda exl,x
        sta pxf
        lda exh,x
        sta pxc
        lda eyl,x
        sta pyf
        lda eyh,x
        sta pyc
        lda #1
        sta incar
        jsr sfx_car
        pla
        cmp #T_TRAFFIC
        bne +
        jsr addheat             ; the car had a driver: that is a crime
        lda #<msg_jack
        ldy #>msg_jack
        jmp message
+:      lda #<msg_drive
        ldy #>msg_drive
        jmp message
leavecar:
        lda spd
        clc
        adc #12
        cmp #25
        bcc +
        lda #<msg_stop
        ldy #>msg_stop
        jmp message
+:      ; a free entity for the car: not one of the last four, which are for the police
        ldx #NENT-5
-:      lda etype,x
        beq +
        dex
        bpl -
        rts
+:      lda #T_PARKED
        sta etype,x
        lda pxf
        sta exl,x
        lda pxc
        sta exh,x
        lda pyf
        sta eyl,x
        lda pyc
        sta eyh,x
        lda carcol
        sta ecol,x
        lda #0
        sta incar
        sta spd
        sta evis,x
        jsr sfx_car
        ; step out to the side when there is room
        lda pa
        clc
        adc #64
        sta mvang
        lda #255
        sta amount
        jsr moveplayer
        jsr moveplayer
        jmp moveplayer

; ============================================================================================== arithmetic
; A (signed) * Y (unsigned) -> rl/rh signed.
smul8:
        sta mc
        cmp #0
        bpl +
        eor #$ff
        clc
        adc #1
+:      sta mp
        sta mp+4
        eor #$ff
        sta mp+2
        sta mp+6
        sec
        lda (mp),y
        sbc (mp+2),y
        sta rl
        lda (mp+4),y
        sbc (mp+6),y
        sta rh
        lda mc
        bpl +
        sec
        lda #0
        sbc rl
        sta rl
        lda #0
        sbc rh
        sta rh
+:      rts

; vl/vh (signed 8.8) * A (signed, 127 = 1.0) -> rl/rh (signed 8.8).
mul16s8:
        sta mc
        eor vh
        sta msign
        lda mc
        bpl +
        eor #$ff
        clc
        adc #1
+:      sta mp
        sta mp+4
        eor #$ff
        sta mp+2
        sta mp+6
        lda vh
        bpl m16p
        sec
        lda #0
        sbc vl
        tay
        lda #0
        sbc vh
        jmp m16g
m16p:   ldy vl
m16g:   sta tmp                 ; |v| high; Y = |v| low
        sec
        lda (mp),y
        sbc (mp+2),y
        sta p0
        lda (mp+4),y
        sbc (mp+6),y
        sta rl
        ldy tmp
        sec
        lda (mp),y
        sbc (mp+2),y
        sta tmp
        lda (mp+4),y
        sbc (mp+6),y
        sta rh
        clc
        lda rl
        adc tmp
        sta rl
        bcc +
        inc rh
+:      asl p0                  ; * 2: 127 is about 128
        rol rl
        rol rh
        lda msign
        bpl +
        sec
        lda #0
        sbc rl
        sta rl
        lda #0
        sbc rh
        sta rh
+:      rts

; Distance A (low) / Y (high), 8.8 -> A = logarithm (28 steps for a factor of 2, 0 = 1/8 cell).
log16:
        cpy #0
        beq lg_near
        cpy #8
        bcs lg_far
        lsr
        lsr
        lsr
        ora hi5,y
        tay
        lda logB,y
        rts
lg_near: tay
        lda logA,y
        rts
lg_far: lda logC,y
        rts

; ============================================================================================== render
; side = fraction * delta: an 8 x 16 bit multiplication with the quarter square tables.
.macro MULSIDE ptr, dlo, dhi, slo, shi
        ldy dlo
        sec
        lda (ptr),y
        sbc (ptr+2),y
        lda (ptr+4),y
        sbc (ptr+6),y
        sta tmp
        ldy dhi
        sec
        lda (ptr),y
        sbc (ptr+2),y
        sta slo
        lda (ptr+4),y
        sbc (ptr+6),y
        sta shi
        clc
        lda slo
        adc tmp
        sta slo
        bcc +
        inc shi
+:
.endmacro

render:
        ; the four multipliers of this frame
        lda pxf
        sta xn
        sta xn+4
        eor #$ff
        sta xn+2
        sta xn+6
        lda #0
        sec
        sbc pxf
        bne +
        lda #$ff
+:      sta xp
        sta xp+4
        eor #$ff
        sta xp+2
        sta xp+6
        lda pyf
        sta yn
        sta yn+4
        eor #$ff
        sta yn+2
        sta yn+6
        lda #0
        sec
        sbc pyf
        bne +
        lda #$ff
+:      sta yp
        sta yp+4
        eor #$ff
        sta yp+2
        sta yp+6

        ; pass 1: the even columns and column 39
        lda #39
        sta col
        jsr castcol
        lda #38
        sta col
-:      jsr castcol
        dec col
        dec col
        bpl -
        ; pass 2: the odd columns. Between two rays that hit the same kind of wall at about the same
        ; distance the wall is interpolated; else a ray is cast.
        lda #37
        sta col
pass2:  ldx col
        lda ctype-1,x
        cmp ctype+1,x
        bne p2cast
        lda ccl-1,x
        cmp ccl+1,x
        bne p2cast
        sec
        lda zlog-1,x
        sbc zlog+1,x
        bcs +
        eor #$ff
        adc #1
+:      cmp #7
        bcs p2cast
        clc
        lda zlog-1,x
        adc zlog+1,x
        ror
        sta zlog,x
        lda ccl-1,x
        sta ccl,x
        sta wcl
        lda ctype-1,x
        sta ctype,x
        sta wtype
        jsr shade
        jmp p2next
p2cast: jsr castcol
p2next: dec col
        dec col
        bpl pass2
        rts

; Casts the ray of column col and draws the column.
castcol:
        ldx col
        lda pa
        clc
        adc angoff,x
        tax                         ; X = angle of this ray
        lda ddxlo,x
        sta dxl
        lda ddxhi,x
        sta dxh
        lda ddylo,x
        sta dyl
        lda ddyhi,x
        sta dyh
        lda sgnx,x
        bmi xneg
        lda #$c8                    ; INY
        sta stepx
        MULSIDE xp, dxl, dxh, sxl, sxh
        jmp xdone
xneg:   lda #$88                    ; DEY
        sta stepx
        MULSIDE xn, dxl, dxh, sxl, sxh
xdone:  lda sgny,x
        bmi yneg
        lda #$e6                    ; INC zp
        sta stepy
        MULSIDE yp, dyl, dyh, syl, syh
        jmp ydone
yneg:   lda #$c6                    ; DEC zp
        sta stepy
        MULSIDE yn, dyl, dyh, syl, syh
ydone:
        ldy pxc
        lda pyc
        ora #>MAP
        sta mrow+1

dda:    lda sxl
        cmp syl
        lda sxh
        sbc syh
        bcs ddy
stepx:  iny
        lda (mrow),y
        bne hitx
        clc
        lda sxl
        adc dxl
        sta sxl
        lda sxh
        adc dxh
        sta sxh
        bcc dda
        lda #$ff
        sta sxl
        sta sxh
        bne dda
ddy:
stepy:  inc mrow+1
        lda (mrow),y
        bne hity
        clc
        lda syl
        adc dyl
        sta syl
        lda syh
        adc dyh
        sta syh
        bcc dda
        lda #$ff
        sta syl
        sta syh
        bne dda

hitx:   sta wtype
        tax
        lda wcol0,x
        sta wcl
        ldx col
        sta ccl,x
        lda sxl
        ldy sxh
        jmp gotdist
hity:   sta wtype
        tax
        lda wcol1,x
        sta wcl
        ldx col
        sta ccl,x
        lda syl
        ldy syh
gotdist:                            ; distance: A = low, Y = high
        cpy #0
        beq dnear
        cpy #8
        bcs dfar
        lsr
        lsr
        lsr
        ora hi5,y
        tay
        lda logB,y
        jmp gotlog
dnear:  tay
        lda logA,y
        jmp gotlog
dfar:   lda logC,y
gotlog: ldx col
        sec
        sbc fishc,x
        bcs +
        lda #0
+:      sta zlog,x
        lda wtype
        sta ctype,x
        ; fall through

; Column col: heights from zlog and wtype, then draw. Colour in wcl.
shade:  ldx col
        ldy zlog,x
        lda hhtab,y
        clc
        adc #HORIZON
        sta ybot
        tya
        ldx wtype
        sec
        sbc hlog,x
        bcs +
        lda #0
+:      tay
        lda #HORIZON
        sec
        sbc hhtab,y
        cpx #W_SEA
        bne +
        lda #HORIZON            ; the sea is flat: from the horizon down to the shore
+:      sta ytop
        lda wchar,x
        sta wch
        ldx col
        ; the same column as in the previous frame: nothing to draw
        cmp prevch,x
        bne +
        lda ytop
        cmp prevyt,x
        bne +
        lda ybot
        cmp prevyb,x
        bne +
        lda wcl
        cmp prevcl,x
        bne +
        rts
+:      lda ytop
        sta prevyt,x
        lda ybot
        sta prevyb,x
        ; fall through

; ---------------------------------------------------------------------------------------------- column
; Draws column X: the wall from pixel row ytop to ybot, character wch, colour wcl.
drawcol:
        ldy ytop
        lda yrow,y
        sta rt
        lda ypart,y
        sta pt
        ldy ybot
        lda yrow,y
        sta rb
        lda ypart,y
        sta pb
        ; sky where the wall was
        lda prevrt,x
        cmp rt
        bcs +
        sta r0
        lda rt
        sta r1
        lda #0
        jsr fillchar
+:      lda rt
        sta prevrt,x
        ; top edge
        lda pt
        beq +
        ldy rt
        jsr putcell             ; A = part = character 1..7
        inc rt
+:      ; wall body: rows rt .. rb-1. With the same look as in the previous frame only the rows
        ; outside the previous body are written.
        lda rt
        cmp rb
        bcs wb_done
        lda wch
        cmp prevch,x
        bne wb_full
        lda wcl
        cmp prevcl,x
        bne wb_full
        lda prevbt,x
        cmp rb
        bcc +
        lda rb
+:      sta r1
        lda rt
        cmp r1
        bcs +
        sta r0
        jsr fillboth
+:      lda prevbb,x
        cmp rt
        bcs +
        lda rt
+:      sta r0
        cmp rb
        bcs wb_done
        lda rb
        sta r1
        jsr fillboth
        jmp wb_done
wb_full:
        lda rt
        sta r0
        lda rb
        sta r1
        jsr fillboth
wb_done:
        lda rt
        sta prevbt,x
        lda rb
        cmp rt
        bcs +
        lda rt
+:      sta prevbb,x
        lda wch
        sta prevch,x
        lda wcl
        sta prevcl,x
        ; bottom edge
        lda pb
        beq +
        ldy rb
        clc
        adc #71                 ; characters 8..14 on the road colour (64 + 7 + part)
        jsr putcell
        inc rb
+:      ; road where the wall was
        lda rb
        cmp prevfs,x
        bcs +
        sta r0
        lda prevfs,x
        sta r1
        lda #64
        jsr fillchar
+:      lda rb
        sta prevfs,x
        rts

; A = character, Y = row, X = column; colour wcl.
putcell:
        sta tmp
        lda rowlo,y
        sta cp
        lda rowhi,y
        sta cp+1
        txa
        tay
        lda tmp
        sta (cp),y
        lda cp+1
        clc
        adc #$d4
        sta cp+1
        lda wcl
        sta (cp),y
        rts

fillboth:
        lda wcl
        jsr fillcol
        lda wch
        ; fall through
; A = character, rows r0 .. r1-1 of column X.
fillchar:
        sta fc_a+1
        ldy r1
        lda row3,y
        sta fc_r+1
        tay
        lda #$60
        sta charseq,y
        ldy r0
        lda row3,y
        sta fc_j+1
fc_a:   lda #0
fc_j:   jsr charseq
fc_r:   ldy #0
        lda #$9d
        sta charseq,y
        rts

fillcol:
        sta fl_a+1
        ldy r1
        lda row3,y
        sta fl_r+1
        tay
        lda #$60
        sta colseq,y
        ldy r0
        lda row3,y
        sta fl_j+1
fl_a:   lda #0
fl_j:   jsr colseq
fl_r:   ldy #0
        lda #$9d
        sta colseq,y
        rts

; ============================================================================================== entities
entities:
        lda #0
        sta npolice
        sta nearcar
        sta ncase
        lda #255
        sta ncdist
        ldx #NENT-1
eloop:  stx ei
        lda etype,x
        bne +
        jmp enext
+:      ; position relative to the player
        sec
        lda exl,x
        sbc pxf
        sta edxl
        lda exh,x
        sbc pxc
        sta edxh
        sec
        lda eyl,x
        sbc pyf
        sta edyl
        lda eyh,x
        sbc pyc
        sta edyh
        ; absolute values
        lda edxh
        bpl +
        sec
        lda #0
        sbc edxl
        sta adxl
        lda #0
        sbc edxh
        sta adxh
        jmp e1
+:      sta adxh
        lda edxl
        sta adxl
e1:     lda edyh
        bpl +
        sec
        lda #0
        sbc edyl
        sta adyl
        lda #0
        sbc edyh
        sta adyh
        jmp e2
+:      sta adyh
        lda edyl
        sta adyl
e2:     lda evis,x
        sta wasvis
        lda #0
        sta evis,x
        jsr behave
        ldx ei
        lda etype,x
        beq enext
        ; the target of the compass is projected at each distance
        inx
        cpx ncase
        beq eprj
        dex
        ; in range for a sprite?
        lda adxh
        cmp #10
        bcs enext
        lda adyh
        cmp #10
        bcs enext
        ; far entities are projected in every second frame only
        ora adxh
        cmp #4
        bcc +
        lda fcount
        eor ei
        and #1
        beq +
        lda wasvis
        beq enext
        lda #1
        sta evis,x
        bne enext
+:
eprj:   jsr project
enext:  ldx ei
        dex
        bmi +
        jmp eloop
+:      ; more police while there is heat
        lda npolice
        cmp heat
        bcs e4
        jsr random
        and #$1f
        bne e4
        ldx #NENT-1             ; the police use the last four entries only: one stays free for the car
-:      lda etype,x             ; that the player leaves
        beq e3
        dex
        cpx #NENT-5
        bne -
e4:     rts
e3:     lda #T_POLCAR           ; the player drives: a police car. On foot: a car or an officer
        ldy incar
        bne e5
        ldy rnd
        bmi e5
        lda #T_POLICE
e5:     sta etype,x
        lda #6
        sta ecol,x
        lda #3
        sta ehp,x
        jmp respawn

; near: carry clear when the entity is nearer than A (1/256 cell) in x and in y.
near:   sta tmp
        lda adxh
        ora adyh
        bne +
        lda adxl
        cmp tmp
        bcs +
        lda adyl
        cmp tmp
        rts
+:      sec
        rts

behave: lda etype,x
        asl
        tay
        lda behtab+1,y
        pha
        lda behtab,y
        pha
        rts
behtab: .word b_none-1, b_ped-1, b_gang-1, b_gang-1, b_parked-1, b_traffic-1, b_case-1, b_medkit-1, b_polcar-1, b_boat-1

b_none: rts

b_parked:
        lda incar
        bne +
        lda #$f0
        jsr near
        bcs +
        ldx ei
        inx
        stx nearcar
+:      rts

b_case: ; the nearest case, for the compass
        lda adxh
        clc
        adc adyh
        cmp ncdist
        bcs +
        sta ncdist
        ldx ei
        inx
        stx ncase
+:      lda #$a0
        jsr near
        bcs +
        ldx ei
        lda #0
        sta etype,x
        dec cases
        lda #5
        jsr addcash
        jsr sfx_pick
        lda #<msg_case
        ldy #>msg_case
        jsr message
        lda cases
        bne +
        lda #3                  ; all cases: the police know it. The boat is the target now.
        sta heat
        lda #<msg_boat
        ldy #>msg_boat
        jsr message
+:      rts

; The boat at the beach: the way out when all cases are collected.
b_boat: lda cases
        bne +
        ldx ei
        inx
        stx ncase               ; the compass shows the boat
        lda #$c0
        jsr near
        bcs +
        lda #2
        sta state
+:      rts

b_medkit:
        lda #$a0
        jsr near
        bcs +
        ldx ei
        jsr respawn
        clc
        lda hp
        adc #40
        cmp #100
        bcc bm1
        lda #100
bm1:    sta hp
        jsr sfx_pick
        lda #<msg_med
        ldy #>msg_med
        jsr message
+:      rts

b_ped:  ; run over by the player's car?
        jsr runover
        bcs +
        rts
+:      ldx ei
        ldy dt
        lda pedspd,y
        sta amount
        lda edir,x
        jsr emove
        bcc +
        jsr random
        and #3
        ldx ei
        sta edir,x
+:      rts
pedspd: .byte 0, 5, 10, 15, 20, 25, 30

b_traffic:
        ; the player on foot is less than one cell away: the driver stops, and the car can be taken
        lda incar
        bne bt_go
        lda adxh
        ora adyh
        bne bt_go
        ldx ei
        inx
        stx nearcar
        rts
bt_go:  ldx ei
        ldy dt
        lda trafspd,y
        sta amount
        lda edir,x
        jsr emove
        bcc +
        jsr random
        and #2
        clc
        adc #1                  ; turn right (1) or left (3)
        ldx ei
        adc edir,x
        and #3
        sta edir,x
+:      rts

; A police car: follows the player while there is heat. It rams the car of the player; next to a player on foot
; it becomes an officer. Without heat it drives away.
b_polcar:
        inc npolice
        lda heat
        bne bp1
        lda wasvis
        bne bt_go
        ldx ei
        sta etype,x             ; A = 0: not in view, it is removed
        rts
bp1:    lda #$c0
        jsr near
        bcs bp2
        lda incar
        bne bp3
        ldx ei                  ; the player is on foot: the officer gets out, the car is gone
        lda #T_POLICE
        sta etype,x
        lda #3
        sta ehp,x
        rts
bp3:    lda hurtcd
        bne +
        lda #6
        jsr hurt
        jsr cr2                 ; the car of the player loses speed
+:      rts
bp2:    ldx ei
        ldy dt
        lda polcspd,y
        sta amount
        jmp chase
polcspd: .byte 0, 30, 60, 90, 120, 150, 180
trafspd: .byte 0, 22, 44, 66, 88, 110, 132

b_gang: ldx ei
        lda etype,x
        cmp #T_POLICE
        bne bg0
        inc npolice
        lda heat
        ora wasvis
        bne bg0
        sta etype,x             ; A = 0: no heat and not in view: the officer goes away
        rts
bg0:    jsr runover
        bcs +
        rts
+:      ldx ei
        ; shoot when the player was in sight and is within 7 cells
        lda wasvis
        beq bg_move
        lda adxh
        cmp #7
        bcs bg_move
        lda adyh
        cmp #7
        bcs bg_move
        sec
        lda etim,x
        sbc dt
        sta etim,x
        bcs bg_move
        jsr random
        and #$1f
        clc
        adc #28
        ldx ei
        sta etim,x
        jsr sfx_shot
        jsr random
        cmp #105
        bcs bg_move
        ldx ei
        lda etype,x
        cmp #T_POLICE
        beq +
        lda #5
        bne bg1
+:      lda #8
bg1:    jsr hurt
bg_move:
        ; keep a distance of about one cell
        lda adxh
        ora adyh
        bne +
        rts
+:      ldx ei
        ldy dt
        lda etype,x
        cmp #T_POLICE
        beq +
        lda gangspd,y
        bne bg2
+:      lda polspd,y
bg2:    sta amount
        ; along the axis with the larger distance, toward the player
chase:  lda adxh
        cmp adyh
        bcc bg_y
        bne bg_x
        lda adxl
        cmp adyl
        bcc bg_y
bg_x:   jsr dirx
        jsr emove
        bcc +
        ldx ei
        jsr diry
        jsr emove
+:      rts
bg_y:   jsr diry
        jsr emove
        bcc +
        ldx ei
        jsr dirx
        jsr emove
+:      rts
dirx:   lda edxh                ; entity - player: negative = the player is to the east
        bmi +
        lda #2
        rts
+:      lda #0
        rts
diry:   lda edyh
        bmi +
        lda #3
        rts
+:      lda #1
        rts
gangspd: .byte 0, 7, 14, 21, 28, 35, 42
polspd:  .byte 0, 10, 20, 30, 40, 50, 60

; The player's car runs over this person: carry clear when it died.
runover:
        lda incar
        beq ro_no
        lda spd
        bpl +
        eor #$ff
+:      cmp #24
        bcc ro_no
        lda #$b0
        jsr near
        bcs ro_no
        ldx ei
        jsr killed
        clc
        rts
ro_no:  sec
        rts

; Entity X died: reward or heat, then it comes back somewhere else.
killed: lda etype,x
        cmp #T_GANG
        beq +
        jsr addheat             ; a citizen or an officer
        lda #<msg_ped
        ldy #>msg_ped
        jsr message
        jmp k2
+:      lda #1
        jsr addcash
        lda #<msg_kill
        ldy #>msg_kill
        jsr message
k2:     jsr sfx_hurt
        ldx ei
        lda etype,x
        cmp #T_POLICE
        bne respawn
        lda #0                  ; police do not come back by themselves
        sta etype,x
        rts

; One more star of heat (5 at most); the time until the heat goes down starts again.
addheat:
        lda heat
        cmp #5
        bcs +
        inc heat
+:      lda #0
        sta heatl
        sta heath
        rts

; Puts entity X on a spawn point away from the player.
respawn:
        lda #3
        sta tmp4
rs1:    jsr random
        and #15
        tay
        lda spawnx,y
        sec
        sbc pxc
        clc
        adc #5
        cmp #11
        bcs rs2
        lda spawny,y
        sec
        sbc pyc
        clc
        adc #5
        cmp #11
        bcs rs2
        dec tmp4
        bne rs1
rs2:    lda spawnx,y
        sta exh,x
        lda spawny,y
        sta eyh,x
        lda #$80
        sta exl,x
        sta eyl,x
        lda #0
        sta evis,x
        lda etype,x
        cmp #T_POLICE
        beq +
        lda #2
        cmp etype,x
        bne rs3
        sta ehp,x
        rts
rs3:    lda #1
        sta ehp,x
+:      rts

; Moves entity X by amount (1/256 cell) in direction A (0 east, 1 south, 2 west, 3 north).
; Carry set when a wall is in the way.
emove:  and #3
        tay
        beq em_e
        dey
        beq em_s
        dey
        beq em_w
        ; north
        sec
        lda eyl,x
        sbc amount
        sta tmp
        lda eyh,x
        sbc #0
        sta tmp2
        sec
        lda tmp
        sbc #$60
        lda tmp2
        sbc #0
        jmp em_ychk
em_s:   clc
        lda eyl,x
        adc amount
        sta tmp
        lda eyh,x
        adc #0
        sta tmp2
        clc
        lda tmp
        adc #$60
        lda tmp2
        adc #0
em_ychk:
        ora #>MAP
        sta mrow+1
        ldy exh,x
        lda (mrow),y
        bne em_block
        lda tmp
        sta eyl,x
        lda tmp2
        sta eyh,x
        clc
        rts
em_w:   sec
        lda exl,x
        sbc amount
        sta tmp
        lda exh,x
        sbc #0
        sta tmp2
        sec
        lda tmp
        sbc #$60
        lda tmp2
        sbc #0
        jmp em_xchk
em_e:   clc
        lda exl,x
        adc amount
        sta tmp
        lda exh,x
        adc #0
        sta tmp2
        clc
        lda tmp
        adc #$60
        lda tmp2
        adc #0
em_xchk:
        tay
        lda eyh,x
        ora #>MAP
        sta mrow+1
        lda (mrow),y
        bne em_block
        lda tmp
        sta exl,x
        lda tmp2
        sta exh,x
        clc
        rts
em_block:
        sec
        rts

; The player loses A health points.
hurt:   sta tmp
        lda #25
        sta hurtcd
        lda #2
        sta $d020
        lda #6
        sta flash
        sec
        lda hp
        sbc tmp
        bcs +
        lda #0
+:      sta hp
        bne +
        lda #1
        sta state
+:      jmp sfx_hurt

; Adds A * 100 to the cash.
addcash:
        sed
        clc
        adc cashb+1
        sta cashb+1
        lda cashb
        adc #0
        sta cashb
        cld
        rts

; ---------------------------------------------------------------------------------------------- projection
; Entity X at edx/edy: depth and screen position. Sets evis, elog, esxl/esxh when it can be seen.
project:
        ldy pa
        lda edxl
        sta vl
        lda edxh
        sta vh
        lda cos127,y
        jsr mul16s8
        lda rl
        sta zl
        lda rh
        sta zh                  ; dx cos
        lda edyl
        sta vl
        lda edyh
        sta vh
        ldy pa
        lda sin127,y
        jsr mul16s8
        clc
        lda zl
        adc rl
        sta zl
        lda zh
        adc rh
        sta zh                  ; z = dx cos + dy sin
        ; behind the player: no sprite (the compass still needs the nearest case)
        bpl +
        ldx ei
        inx
        cpx ncase
        beq +
        rts
+:      ldy pa
        lda cos127,y
        jsr mul16s8
        lda rl
        sta lxl
        lda rh
        sta lxh                 ; dy cos
        lda edxl
        sta vl
        lda edxh
        sta vh
        ldy pa
        lda sin127,y
        jsr mul16s8
        sec
        lda lxl
        sbc rl
        sta lxl
        lda lxh
        sbc rh
        sta lxh                 ; lateral = dy cos - dx sin
        jmp pr_go
pr_out: rts
pr_go:
        ldx ei
        ; the compass: where is the nearest case
        lda etype,x
        jsr setcompass
        ; behind the player, or too near
        lda zh
        bmi pr_out
        bne +
        lda zl
        cmp #$40
        bcc pr_out
+:      lda zl
        ldy zh
        jsr log16
        sta logz
        ; |lateral| * 8
        lda lxh
        sta tmp3                ; sign
        bpl +
        sec
        lda #0
        sbc lxl
        sta lxl
        lda #0
        sbc lxh
        sta lxh
+:      asl lxl
        rol lxh
        bcs pr_out
        asl lxl
        rol lxh
        bcs pr_out
        asl lxl
        rol lxh
        bcs pr_out
        lda lxl
        ldy lxh
        jsr log16
        sec
        sbc logz
        bcs +
        clc
        adc #44
        bcs pr_idx
        lda #0
        beq pr_px
+:      clc
        adc #44
        bcs pr_out
pr_idx: tay
        lda atanpx,y
pr_px:  cmp #190
        bcs pr_out
        sta tmp                 ; pixels from the centre
        ldx ei
        lda tmp3
        bmi +
        clc
        lda #160
        adc tmp
        sta esxl,x
        lda #0
        adc #0
        sta esxh,x
        jmp pr_col
+:      sec
        lda #160
        sbc tmp
        sta esxl,x
        lda #0
        sbc #0
        sta esxh,x
pr_col: ; the wall in that column hides it?
        lda esxh,x
        bmi pr_c0
        lsr
        lda esxl,x
        ror
        lsr
        lsr
        cmp #40
        bcc +
        lda #39
        bne +
pr_c0:  lda #0
+:      tay
        lda zlog,y
        clc
        adc #3
        bcs +
        cmp logz
        bcc pr_no
+:      lda logz
        sta elog,x
        lda tmp
        sta eoff,x
        lda #1
        sta evis,x
pr_no:  rts

; The nearest case relative to the view: 0 ahead, 1 right, 2 behind, 3 left.
setcompass:
        inx
        cpx ncase
        beq +
        dex
        rts
+:      dex
        ; |lateral|
        lda lxh
        bpl +
        sec
        lda #0
        sbc lxl
        sta tmp
        lda #0
        sbc lxh
        jmp sc1
+:      ldy lxl
        sty tmp
sc1:    sta tmp2                ; |lateral| in tmp/tmp2
        lda zh
        bmi sc_neg
        ; z >= |lateral| ?
        lda zl
        cmp tmp
        lda zh
        sbc tmp2
        bcc sc_side
        lda #0
        beq sc_set
sc_neg: clc
        lda zl
        adc tmp
        lda zh
        adc tmp2
        bcs sc_side             ; -z < |lateral|
        lda #2
        bne sc_set
sc_side:
        lda lxh
        bmi +
        lda #1
        bne sc_set
+:      lda #3
sc_set: sta compass
        rts

; ============================================================================================== sprites
sprites:
        lda #0
        sta s_en
        sta s_msb
        sta s_exp
        ; sprite 0: the gun or the steering wheel
        lda #184-24
        sta $d000
        lda #168
        sta $d001
        lda #1
        sta s_en
        sta s_exp
        lda incar
        beq +
        lda #$c0+SH_WHEEL
        sta SPRPTR
        lda carcol
        sta $d027
        jmp sp1
+:      lda gunfl
        beq +
        lda #$c0+SH_GUNFIRE
        sta SPRPTR
        lda #7
        sta $d027
        bne sp1
+:      lda #$c0+SH_GUN
        sta SPRPTR
        lda #12
        sta $d027
sp1:    lda #1
        sta sprn
        ; the nearest visible entities, nearest first
sp_next:
        lda #255
        sta bestl
        sta besti
        ldx #NENT-1
sp_sel: lda evis,x
        cmp #1
        bne +
        lda elog,x
        cmp bestl
        bcs +
        sta bestl
        stx besti
+:      dex
        bpl sp_sel
        ldx besti
        bpl +
        jmp sp_done
+:      lda #2
        sta evis,x
        stx ei
        jsr drawentity
        lda sprn
        cmp #8
        bcc sp_next
sp_done:
        lda #0
        sta shoot
        lda s_en
        sta $d015
        lda s_msb
        sta $d010
        lda s_exp
        sta $d017
        sta $d01d
        rts

; Entity ei: choose shape and size, hit test for a shot, set the sprite(s).
drawentity:
        ldx ei
        lda esxl,x
        sta spx_l
        lda esxh,x
        sta spx_h
        lda ecol,x
        sta spcol
        ldy elog,x
        sty logz
        lda hhtab,y
        sta tmp3                ; half wall height at this depth
        lda etype,x
        cmp #T_PARKED
        bcc de_person
        cmp #T_CASE
        bcc +
        cmp #T_POLCAR
        beq +
        jmp de_pickup
+:      jmp de_car

de_person:
        ; top of the head: a little above the horizon
        lda tmp3
        lsr
        lsr
        lsr
        sta tmp
        sec
        lda #HORIZON
        sbc tmp
        sta spy
        ; walk animation
        lda ticks
        and #8
        lsr
        sta tmp4                ; 0 or 4: frame offset
        lda logz
        cmp #128
        bcs dp_a2
        ; big: two sprites
        lda sprn
        cmp #7
        bcs dp_a2
        lda #22
        jsr hittest
        lda #1
        sta spexp
        lda #24
        sta sphw
        clc
        lda #SH_PERSON
        adc tmp4
        sta spshape
        jsr setsprite
        clc
        lda spy
        adc #42
        sta spy
        inc spshape
        jmp setsprite
dp_a2:  cmp #153
        bcs dp_b2
        lda #14
        jsr hittest
        lda #1
        sta spexp
        lda #24
        sta sphw
        clc
        lda #SH_PERSON+2
        adc tmp4
        sta spshape
        jmp setsprite
dp_b2:  cmp #165
        bcs dp_a
        lda #10
        jsr hittest
        lda #1
        sta spexp
        lda #24
        sta sphw
        clc
        lda #SH_PERSON+3
        adc tmp4
        sta spshape
        jmp setsprite
dp_a:   cmp #177
        bcs dp_b
        lda #7
        jsr hittest
        lda #0
        sta spexp
        lda #12
        sta sphw
        clc
        lda #SH_PERSON+2
        adc tmp4
        sta spshape
        jmp setsprite
dp_b:   lda #6
        jsr hittest
        lda #0
        sta spexp
        lda #12
        sta sphw
        clc
        lda #SH_PERSON+3
        adc tmp4
        sta spshape
        jmp setsprite

de_car: cmp #T_POLCAR
        bne +
        lda ticks               ; the light of a police car: blue and red in turn
        and #8
        beq +
        lda #2
        sta spcol
+:      lda logz
        cmp #145
        bcs dc_a2
        lda sprn
        cmp #7
        bcs dc_a2
        ; big: two sprites side by side, on the ground
        clc
        lda #HORIZON-42
        adc tmp3
        sta spy
        lda #1
        sta spexp
        lda #0
        sta sphw
        lda #SH_CAR+1
        sta spshape
        jsr setsprite           ; right half: from the centre
        lda #48
        sta sphw
        lda #SH_CAR
        sta spshape
        jmp setsprite
dc_a2:  cmp #173
        bcs dc_a
        clc
        lda #HORIZON-20
        adc tmp3
        sta spy
        lda #1
        sta spexp
        lda #24
        sta sphw
        lda #SH_CAR+2
        sta spshape
        jmp setsprite
dc_a:   clc
        lda #HORIZON-10
        adc tmp3
        sta spy
        lda #0
        sta spexp
        lda #12
        sta sphw
        lda #SH_CAR+2
        sta spshape
        jmp setsprite

de_pickup:
        ldy #SH_CASE
        cmp #T_CASE
        beq dk1
        ldy #SH_MEDKIT
        cmp #T_MEDKIT
        beq dk1
        ldy #SH_BOAT
dk1:    sty spshape
        lda logz
        cmp #140
        bcs +
        clc
        lda #HORIZON-42
        adc tmp3
        sta spy
        lda #1
        sta spexp
        lda #24
        sta sphw
        jmp setsprite
+:      clc
        lda #HORIZON-21
        adc tmp3
        sta spy
        lda #0
        sta spexp
        lda #12
        sta sphw
        jmp setsprite

; A shot hits the first (nearest) person within A pixels of the centre.
hittest:
        ldx shoot
        beq +
        ldx ei
        cmp eoff,x
        bcc +
        lda #0
        sta shoot
        dec ehp,x
        bne ht1
        jsr killed
        jmp ht2
ht1:    jsr sfx_hurt
ht2:    ldx ei
        lda #1
        sta spcol               ; a white flash
+:      rts

; Sets sprite sprn: centre spx, top spy (view coordinates), half width sphw, shape, colour, expansion.
ss_x:   rts
setsprite:
        ldx sprn
        cpx #8
        bcs ss_x
        ; x = 24 + centre - half width
        sec
        lda spx_l
        sbc sphw
        sta tmp
        lda spx_h
        sbc #0
        sta tmp2
        clc
        lda tmp
        adc #24
        sta tmp
        lda tmp2
        adc #0
        sta tmp2
        bmi ss_no               ; left of the screen
        beq +
        lda tmp
        cmp #$58                ; x >= 344
        bcs ss_x
+:      lda spy
        cmp #200
        bcs ss_no
        txa
        asl
        tay
        lda tmp
        sta $d000,y
        clc
        lda spy
        adc #50
        sta $d001,y
        lda bits,x
        ora s_en
        sta s_en
        lda tmp2
        beq +
        lda bits,x
        ora s_msb
        sta s_msb
+:      lda spexp
        beq +
        lda bits,x
        ora s_exp
        sta s_exp
+:      clc
        lda spshape
        adc #$c0
        sta SPRPTR,x
        lda spcol
        sta $d027,x
        inc sprn
ss_no:  rts
bits:   .byte 1, 2, 4, 8, 16, 32, 64, 128

; ============================================================================================== status
message:
        sta tmp3
        sty tmp4
        jsr clearmsg
        lda #$c0
        sta txtor
        lda tmp3
        ldy tmp4
        jsr print
        lda #120
        sta msgt
        rts

clearmsg:
        ldx #39
        lda #$e0
-:      sta SCREEN+23*40,x
        dex
        bpl -
        rts

hud:    ; not in every frame
        inc hudt
        lda hudt
        and #3
        beq +
        rts
+:      ; the waves of the sea move
        ldx #7
hw1:    lda CHARSET+22*8,x
        lsr
        bcc hw2
        ora #$80
hw2:    sta CHARSET+22*8,x
        dex
        bpl hw1
        ; health: ten cells
        lda hp
        clc
        adc #9
        ldx #0
-:      cmp #10
        bcc +
        sbc #10
        inx
        bne -
+:      stx tmp
        ldx #0
hb:     lda #11
        cpx tmp
        bcs hb1
        lda #5
        ldy hp
        cpy #35
        bcs hb1
        lda #2
hb1:    sta COLOR+21*40+8,x
        inx
        cpx #10
        bne hb
h2:     ; cash: five digits and "00"
        lda cashb
        and #$0f
        ora #$f0
        sta SCREEN+21*40+27
        lda cashb+1
        lsr
        lsr
        lsr
        lsr
        ora #$f0
        sta SCREEN+21*40+28
        lda cashb+1
        and #$0f
        ora #$f0
        sta SCREEN+21*40+29
        ; heat: stars
        ldx #0
-:      lda #$e0
        cpx heat
        bcs h3
        lda #$ea
h3:     sta SCREEN+22*40+6,x
        inx
        cpx #5
        bne -
        ; cases
        sec
        lda #NCASES
        sbc cases
        ora #$f0
        sta SCREEN+22*40+19
        ; frames per second
        lda fps
        ldx #0
-:      cmp #10
        bcc +
        sbc #10
        inx
        bne -
+:      ora #$f0
        sta SCREEN+22*40+38
        txa
        ora #$f0
        sta SCREEN+22*40+37
        ; compass, or the car hint
        lda nearcar
        beq +
        lda #<hud_car
        ldy #>hud_car
        jmp print
+:      lda compass
        asl
        tax
        lda comptab,x
        ldy comptab+1,x
        jmp print

comptab: .word hud_c0, hud_c1, hud_c2, hud_c3

hud1:   .byte 21, 1
        .text "HEALTH              CASH $00000"
        .byte 0
hud2:   .byte 22, 1
        .text "HEAT        CASES 0/8           FPS 00"
        .byte 0
hud4:   .byte 24, 1
        .text "NEXT GOAL:"
        .byte 0
hud_c0: .byte 24, 12
        .text "AHEAD                   "
        .byte 0
hud_c1: .byte 24, 12
        .text "TO THE RIGHT            "
        .byte 0
hud_c2: .byte 24, 12
        .text "BEHIND YOU              "
        .byte 0
hud_c3: .byte 24, 12
        .text "TO THE LEFT             "
        .byte 0
hud_car: .byte 24, 12
        .text "SPACE: TAKE THIS CAR    "
        .byte 0
msg_go: .byte 23, 1
        .text "FIND THE EIGHT CASES."
        .byte 0
msg_beach: .byte 23, 1
        .text "THE BEACH."
        .byte 0
msg_jack: .byte 23, 1
        .text "YOU TOOK THE CAR. THE POLICE COME."
        .byte 0
msg_boat: .byte 23, 1
        .text "ALL CASES! NOW ESCAPE WITH THE BOAT."
        .byte 0
msg_case: .byte 23, 1
        .text "A CASE! $500"
        .byte 0
msg_med: .byte 23, 1
        .text "FIRST AID."
        .byte 0
msg_kill: .byte 23, 1
        .text "ENEMY DOWN. $100"
        .byte 0
msg_ped: .byte 23, 1
        .text "THAT IS A CRIME. THE POLICE COME."
        .byte 0
msg_drive: .byte 23, 1
        .text "YOU DRIVE. SPACE: GET OUT."
        .byte 0
msg_stop: .byte 23, 1
        .text "STOP THE CAR FIRST."
        .byte 0
msg_dead: .byte 23, 1
        .text "YOU ARE DEAD. PRESS FIRE.          "
        .byte 0
msg_won: .byte 23, 1
        .text "YOU ESCAPED WITH THE CASH! FIRE.   "
        .byte 0

; ============================================================================================== sound
; Voice 1 and 2 play the music. Voice 3 has the effects; without an effect it has the siren (heat) or the engine.
sfx_gun:
        ldx #1
        bne sfx
sfx_shot:                       ; an enemy shoots: lower and shorter
        ldx #2
        bne sfx
sfx_pick:
        ldx #3
        bne sfx
sfx_hurt:
        ldx #4
        bne sfx
sfx_car:
        ldx #5
sfx:    lda sfxlen-1,x
        sta sfx3                ; first: from now the interrupt does not write the siren or the engine
        lda #0
        sta v3m
        sta $d412
        lda sfxad-1,x
        sta $d413
        lda sfxsr-1,x
        sta $d414
        lda sfxsw-1,x
        sta sswp
        lda sfxfq-1,x
        sta sfreq
        sta $d40f
        lda sfxct-1,x
        sta $d412
        rts
;               gun  shot pick hurt car
sfxlen: .byte   5,   4,   10,  8,   10
sfxad:  .byte   $00, $00, $09, $09, $08
sfxsr:  .byte   $f9, $a7, $00, $00, $00
sfxfq:  .byte   $28, $12, $48, $0a, $05
sfxsw:  .byte   $fd, $fe, $06, $ff, $01
sfxct:  .byte   $81, $81, $11, $21, $21

; Starts tune A (0 the city, 1 the chase) when it is not the current one.
tune:   cmp curtune
        beq tn_x
        php
        sei
        sta curtune
        asl
        asl
        tax
        lda tunetab,x
        sta mptr
        sta mstartl
        lda tunetab+1,x
        sta mptr+1
        sta mstarth
        lda tunetab+2,x
        sta mptr+2
        sta mstartl+2
        lda tunetab+3,x
        sta mptr+3
        sta mstarth+2
        ldx curtune
        lda tempotab,x
        sta mtempo
        lda #0
        sta mtick
        lda #1
        sta mdur
        sta mdur+2
        sta muson
        ldx #13                 ; the instruments of voice 1 and 2
tn1:    lda musregs,x
        sta $d400,x
        dex
        bpl tn1
        plp
tn_x:   rts
;                freq  pulse  ctrl AD   SR
musregs: .byte   0, 0, 0, 8,  $40, $0a, $69
         .byte   0, 0, 0, 0,  $20, $09, $58
mwave:  .byte $40, 0, $20       ; waveform of voice 1 (pulse) and 2 (sawtooth), indexed 0 and 2
sidofs: .byte 0, 0, 7
mstartl: .byte 0, 0, 0
mstarth: .byte 0, 0, 0

musoff: lda #0
        sta muson
        sta $d404
        sta $d40b
        lda #$ff
        sta curtune
        rts

; Called by the interrupt in each 1/50 s: one tick of the music and of voice 3.
sound:  lda muson
        beq snd1
        dec mtick
        bpl snd1
        lda mtempo
        sta mtick
        ldx #2
mv:     dec mdur,x
        beq mnew
        lda mdur,x
        cmp #1
        bne mnext
mrest:  ldy sidofs,x            ; the last step of a note, or a rest: gate off
        lda mwave,x
        sta $d404,y
        bne mnext
mnew:   lda (mptr,x)
        cmp #$ff
        bne mn1
        lda mstartl,x           ; the end of the stream: from the start again
        sta mptr,x
        lda mstarth,x
        sta mptr+1,x
        bne mnew
mn1:    inc mptr,x
        bne mn2
        inc mptr+1,x
mn2:    pha
        lsr
        lsr
        lsr
        lsr
        lsr
        tay
        lda durtab,y
        sta mdur,x
        pla
        and #$1f
        beq mrest
        clc
        adc mbase,x
        sta mnote
        ldy sidofs,x
        stx mx
        ldx mnote
        lda freqlo,x
        sta $d400,y
        lda freqhi,x
        sta $d401,y
        ldx mx
        lda mwave,x
        ora #1
        sta $d404,y
mnext:  dex
        dex
        bpl mv
snd1:   lda sfx3
        beq snd_idle
        dec sfx3
        clc
        lda sfreq
        adc sswp
        sta sfreq
        sta $d40f
        rts
snd_idle:
        ldy #0
        lda ingame
        beq sn3
        lda state
        bne sn3
        ldy #2
        lda heat
        beq sn0
        lda ticks               ; the siren: 2.5 s on and 2.5 s off
        bmi sn0
        dey
        bne sn3
sn0:    lda incar
        bne sn3
        ldy #0
sn3:    cpy v3m
        beq sn4
        sty v3m                 ; a change: the gate is off for one tick, thus the envelope starts again
        ldy #0
sn4:    dey
        bmi snd_off
        beq snd_sir
        lda spd                 ; the engine: the pitch follows the speed
        bpl sn2
        eor #$ff
sn2:    lsr
        lsr
        lsr
        clc
        adc #2
        sta $d40f
        lda #$60
        ldx #$21
        bne snd_set
snd_sir:
        lda ticks               ; two tones
        and #$10
        beq sn1
        lda #$0b
sn1:    clc
        adc #$1f
        sta $d40f
        lda #$70
        ldx #$11
snd_set:
        sta $d414
        lda #0
        sta $d413
        stx $d412
        rts
snd_off:
        lda #0
        sta $d412
        rts

; ============================================================================================== data
; Building types 0..15: colour of the faces a ray hits while it moves in x / in y, character, height.
; Type 12 is a tree or a palm, 13 the wall around the city, 14 the sea (W_SEA), 15 a beach hut.
wcol0:  .byte 0, 15, 12, 10,  8, 13, 15,  7,  3, 12, 14, 10,  5, 12, 14, 8
wcol1:  .byte 0, 12, 11,  2,  9,  5, 12,  8, 14, 11,  4,  2,  9, 11, 14, 9
wchar:  .byte 0, 15, 16+128, 18+192, 16+192, 17+128, 19+128, 18+192, 17+192, 16+128, 19+192, 20+192, 21+192, 18+192, 22, 20+128
hlog:   .byte 0, 0, 44, 28, 44, 65, 79, 28, 44, 65, 44, 28, 0, 44, 0, 0

prevrt: .fill 40, 10
prevfs: .fill 40, 10
prevbt: .fill 40, 10
prevbb: .fill 40, 10
prevch: .fill 40, 0
prevyt: .fill 40, 0
prevyb: .fill 40, 0
prevcl: .fill 40, 0
        .byte 0
ctype:  .fill 40, 0
        .byte 0
ccl:    .fill 40, 0
        .byte 0
zlog:   .fill 40, 0
scratch: .fill 40, 0

etype:  .fill NENT, 0
exl:    .fill NENT, 0
exh:    .fill NENT, 0
eyl:    .fill NENT, 0
eyh:    .fill NENT, 0
edir:   .fill NENT, 0
etim:   .fill NENT, 0
ehp:    .fill NENT, 0
ecol:   .fill NENT, 0
evis:   .fill NENT, 0
elog:   .fill NENT, 0
esxl:   .fill NENT, 0
esxh:   .fill NENT, 0
eoff:   .fill NENT, 0

        .assert * < SPRITES, "the code runs into the sprite shapes"

* = $4000
chardata:
        .byte 0,0,0,0,0,0,0,0                               ; 0 empty
        .byte 0,255,255,255,255,255,255,255                 ; 1..7 top edge: the upper n rows are sky
        .byte 0,0,255,255,255,255,255,255
        .byte 0,0,0,255,255,255,255,255
        .byte 0,0,0,0,255,255,255,255
        .byte 0,0,0,0,0,255,255,255
        .byte 0,0,0,0,0,0,255,255
        .byte 0,0,0,0,0,0,0,255
        .byte 255,0,0,0,0,0,0,0                             ; 8..14 bottom edge: the upper n rows are wall
        .byte 255,255,0,0,0,0,0,0
        .byte 255,255,255,0,0,0,0,0
        .byte 255,255,255,255,0,0,0,0
        .byte 255,255,255,255,255,0,0,0
        .byte 255,255,255,255,255,255,0,0
        .byte 255,255,255,255,255,255,255,0
        .byte 255,255,255,255,255,255,255,255               ; 15 solid
        .byte 255,153,153,153,255,255,255,255               ; 16 two windows
        .byte 255,129,129,129,129,255,255,255               ; 17 one wide window
        .byte 255,255,255,0,255,255,255,0                   ; 18 bricks / floors
        .byte 219,219,219,219,219,219,219,219               ; 19 glass tower: vertical bands
        .byte 255,195,195,195,195,195,255,255               ; 20 shop window
        .byte 189,255,231,255,126,255,219,255               ; 21 leaves
        .byte $ff,$cf,$33,$fc,$ff,$f9,$66,$9f               ; 22 the sea: waves (hud moves them)
        .fill 512-23*8, 0

        .include "data.inc"
        .include "tables.inc"
        .include "city.inc"
