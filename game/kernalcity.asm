; Kernal City - a first-person city game for the Commodore 64.
;
; A character mode raycaster (extended colour mode) draws the city and the beach; people, cars and pickups are
; sprites. Joystick in port 2: turn, walk / drive, fire. SPACE: take a car (also one with a driver) or get out.
; The goal: collect the eight cases, then escape with the boat at the beach. Crimes give heat: the police come
; on foot and by car. The music (two SID voices) changes to a chase tune while there is heat.
;
; Build: ./build.sh (see ../AGENTS.md). It runs gen.py (writes tables.inc, data.inc, defs.inc),
;        assembles this file and writes the media files to ../release.

        .target c64
        .include "defs.inc"

SCREEN  = $0400
COLOR   = $d800
SPRITES = $3000            ; sprite shapes: pointer $c0 + shape number
CHARSET = $3800
MAP     = $8000            ; MAPH rows, 256 bytes apart: cell (x, y) at MAP + y*256 + x. A free cell has its
                           ; floor type (F_ROAD ...), a wall has $80 + the building type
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
W_FAR     = 13             ; the skyline where a ray ends at the distance FAR
FLOORFAR  = 8              ; changes of the floor are drawn up to this distance (cells)

; ---------------------------------------------------------------------------------------------- variables
; Arrays without a start value are above the program (the program ends below BSS; build.sh checks the end with
; the cartridge). The prev* and pf* arrays hold what is on the screen, for each column; the c* arrays hold the
; result of the ray of each column (see render); the e* arrays are the entities.
BSS     = $7000
prevrt  = BSS+0
pfFs    = BSS+40
pfR1    = BSS+80
pfR2    = BSS+120
pfR3    = BSS+160
pfTa    = BSS+200
pfTb    = BSS+240
prevbt  = BSS+280
prevbb  = BSS+320
prevch  = BSS+360
prevyt  = BSS+400
prevyb  = BSS+440
prevcl  = BSS+480
ctype   = BSS+521
ccl     = BSS+562
craw    = BSS+603
cfl1    = BSS+644
cfl2    = BSS+684
cfl3    = BSS+724
cTa     = BSS+764
cTb     = BSS+804
cok     = BSS+844
zlog    = BSS+884
scratch = BSS+924
etype   = BSS+964
exl     = BSS+996
exh     = BSS+1028
eyl     = BSS+1060
eyh     = BSS+1092
edir    = BSS+1124
etim    = BSS+1156
ehp     = BSS+1188
ecol    = BSS+1220
evis    = BSS+1252
elog    = BSS+1284
esxl    = BSS+1316
esxh    = BSS+1348
eoff    = BSS+1380
vlist   = BSS+1412         ; the entities in view (32)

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
zone    = $ac              ; floor type of the cell of the player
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
turnt   = $bd              ; ticks since the start of a turn: a turn starts slow, thus the aim can be exact
rng     = $be              ; state of rand16 (2)
want    = $c0              ; floor type that a place for an entity must have
fcur    = $c1              ; floor of the cell that the ray is in
fn      = $c2              ; number of floor changes along the ray (3 at most)
fty     = $c3              ; floor types along the ray, nearest first (4)
fdl     = $c7              ; distances of the changes (3)
fdh     = $ca
nR      = $cd              ; screen lines (pixels) of the changes (3), 0 = none
nTa     = $d0              ; the four floor types, packed: type 0 + 8 * type 1
nTb     = $d1              ; type 2 + 8 * type 3
vbot    = $d2              ; rows 0 .. vbot-1 are the view: 20, or 16 with the dashboard of a car
fs      = $d3              ; first row of the floor in the column
fchg    = $d4              ; the wall of the column changed
gx0     = $d5              ; rectangle of the city generator
gy0     = $d6
gw      = $d7
gh      = $d8
gbx     = $d9              ; block of the city generator
gby     = $da
ewalk   = $db              ; 1: emove does not go onto the road (people stay on the pavement and the crossings)
lpxf    = $dc              ; place and angle of the view that is on the screen
lpxc    = $dd
lpyf    = $de
lpyc    = $df
lpa     = $e0
rdirty  = $e1              ; 1: the view was cleared, each column is drawn again
noshade = $e2              ; 1: castcol does not draw its column
rfn     = $e3
vn      = $e4              ; number of entries in vlist
splitln = $e5              ; raster line where the status mode starts: below the view, or above the dashboard
entt    = $e6              ; frames until the player sits in the car entcar
entcar  = $e7
fr      = $e8              ; row of the cell where the floor changes
fup     = $e9              ; floor type above the change
wonly   = $ed              ; 1: castcol finds the wall only, the floor of the column stays
foff    = $ef              ; 256 - the number of cells where a ray ends
efar    = $f0              ; wall-only ray: 0 the left neighbour has the far wall, 2 the right one
dqc     = $ee              ; derive: 1 when the column is between two different walls
fdif    = $ea              ; the changes that moved (3)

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
        lda #$fe                ; the sprites of the entities are behind the text and behind the dashboard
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
        lda splitln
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
        jsr mkcity
        ; entities: type, colour and health from the tables. A place is fixed (ini_x) or the generator finds a
        ; free cell with the floor type ini_fl.
        ldx #0
gi_ent: lda ini_type,x
        sta etype,x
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
        lda #$80
        sta exl,x
        sta eyl,x
        lda etype,x
        beq gi_nx
        lda ini_x,x
        bne gi_fix
        lda ini_fl,x
        sta want
gi_try: jsr rand16
        and #$7f
        cmp #MAPW
        bcs gi_try
        sta exh,x
        tay
        jsr rand16
        and #$7f
        cmp #MAPH
        bcs gi_try
        sta eyh,x
        ora #>MAP
        sta mrow+1
        lda (mrow),y
        cmp want
        bne gi_try
        cpy #STARTX+9               ; not next to the start
        bcs gi_dir
        lda eyh,x
        cmp #STARTY+9
        bcc gi_try
        bcs gi_dir
gi_fix: sta exh,x
        lda ini_y,x
        sta eyh,x
gi_dir: lda etype,x
        cmp #T_TRAFFIC
        bne gi_nx
        jsr lanedir
gi_nx:  inx
        cpx #NENT
        beq gi_end
        jmp gi_ent
gi_end:
        lda #$e0                    ; the boat lies at the end of the pier
        sta exl+BOATENT
        ; screen: sky above the horizon, road below, the status panel
        lda #20
        sta vbot
        lda #210
        sta splitln
        lda #0
        sta entt
        jsr clrview
        ldx #199
gi_st:  lda #$e0
        sta SCREEN+800,x
        lda #12
        sta COLOR+800,x
        dex
        cpx #$ff
        bne gi_st
        ldx #39
gi_s2:  lda #11
        sta COLOR+800,x
        dex
        bpl gi_s2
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
        lda #15
        sta $d023          ; windows in the light, the pavement
        lda #0
        sta $d024          ; dark windows, mortar
        ; state
        lda #STARTX
        sta pxc
        lda #STARTY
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
        sta ewalk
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
        sta turnt
        sta nearcar
        sta ncase
        sta compass
        sta shoot
        lda #F_PAVE
        sta zone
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

; Rows 0-19: sky above the horizon and road below, and the renderer draws each column again.
clrview:
        ldx #0
cv1:    lda #0
        sta SCREEN,x
        sta SCREEN+200,x
        lda #64
        sta SCREEN+400,x
        sta SCREEN+600,x
        inx
        cpx #200
        bne cv1
        ldx #39
cv2:    lda #10
        sta prevrt,x
        sta pfFs,x
        sta prevbt,x
        sta prevbb,x
        lda #0
        sta prevch,x
        sta prevyt,x
        sta prevyb,x
        sta pfR1,x
        sta pfR2,x
        sta pfR3,x
        sta pfTa,x
        sta pfTb,x
        dex
        bpl cv2
        lda #1
        sta rdirty
        rts

; ============================================================================================== the city
; The city is made from a seed: the same city in each game. A grid of streets with a pitch of 8 cells: a street
; is pavement, two lanes, pavement (cells 1-4 of 8), a block is 4 x 4 cells (5-8). Traffic drives on the right:
; the lane x & 7 = 2 goes south and 3 north, the lane y & 7 = 2 goes west and 3 east. East of column SANDX is
; the beach, then the sea with a pier for the boat.

; A 16-bit xorshift generator (shifts 7, 9, 8): A = the next number. X and Y are kept.
rand16: lda rng+1
        lsr
        lda rng
        ror
        eor rng+1
        sta rng+1
        ror
        eor rng
        sta rng
        eor rng+1
        sta rng+1
        rts

mkcity: lda #$c6
        sta rng
        lda #$4b
        sta rng+1
        lda #0
        sta mrow
        ; streets, pavements, the beach and the sea
        ldx #MAPH-1
mc_row: txa
        ora #>MAP
        sta mrow+1
        txa
        lsr
        lsr
        and #7
        tay
        lda coast,y
        sta tmp4                    ; the first column of the sea in this row
        txa
        and #7
        tay
        lda cls3,y
        sta tmp
        stx tmp2
        ldy #MAPW-1
mc_cell:
        cpy #SANDX
        bcc mc_city
        lda #F_SAND
        cpy tmp4
        bcc mc_put
        lda #$80+W_SEA
        bne mc_put
mc_city:
        tya
        and #7
        tax
        lda cls1,x
        adc tmp                     ; (carry is clear)
        tax
        lda cellt,x
mc_put: sta (mrow),y
        dey
        bpl mc_cell
        ldx tmp2
        dex
        bpl mc_row
        ; the edge of the city: buildings in the north, the south and the west
        ldy #MAPW-1
mc_b1:  lda #$8f
        cpy #SANDX
        bcs mc_b1a
        tya
        lsr
        lsr
        and #7
        clc
        adc #$82
mc_b1a: sta MAP,y
        sta MAP+(MAPH-1)*256,y
        lda MAP+$100,y              ; the outer pavement has no crossing
        cmp #F_CROSS
        bne mc_b1b
        lda #F_PAVE
        sta MAP+$100,y
mc_b1b: lda MAP+(MAPH-2)*256,y
        cmp #F_CROSS
        bne mc_b1c
        lda #F_PAVE
        sta MAP+(MAPH-2)*256,y
mc_b1c: dey
        bpl mc_b1
        ldx #MAPH-1
mc_b2:  txa
        ora #>MAP
        sta mrow+1
        txa
        lsr
        lsr
        and #7
        clc
        adc #$82
        ldy #0
        sta (mrow),y
        iny
        jsr mc_nocr
        ldy #SANDX-1
        jsr mc_nocr
        dex
        bpl mc_b2
        ; the blocks
        lda #5
        sta gby
mc_by:  lda #5
        sta gbx
mc_bx:  jsr block
        clc
        lda gbx
        adc #8
        sta gbx
        cmp #SANDX-4
        bcc mc_bx
        clc
        lda gby
        adc #8
        sta gby
        cmp #MAPH-5
        bcc mc_by
        ; Some parts of a street between two crossings have a building: a street ends there, and no view is
        ; long. Each crossing keeps a street in x and a street in y.
        lda #8
        sta gby                     ; street n = 8 .. 1 (in x), part gbx = 9 .. 0
mc_h1:  lda #9
        sta gbx
mc_h2:  lda gby
        asl
        adc gby
        adc gbx
        and #3
        bne mc_h3
        lda gbx
        asl
        asl
        asl
        adc #4
        sta gx0
        lda gby
        asl
        asl
        asl
        adc #1
        sta gy0
        lda #6
        ldx #4
        jsr mc_seg
mc_h3:  dec gbx
        bpl mc_h2
        dec gby
        bne mc_h1
        lda #9
        sta gbx                     ; street m = 9 .. 1 (in y), part gby = 8 .. 0
mc_v1:  lda #8
        sta gby
mc_v2:  lda gbx
        asl
        adc gbx
        adc gby
        adc #2
        and #3
        bne mc_v3
        lda gbx
        asl
        asl
        asl
        adc #1
        sta gx0
        lda gby
        asl
        asl
        asl
        adc #4
        sta gy0
        adc #1                      ; not next to a park or a square: each free cell stays connected to a street
        ora #>MAP
        sta mrow+1
        jsr mc_open
        bcs mc_v3
        lda mrow+1
        adc #3
        sta mrow+1
        jsr mc_open
        bcs mc_v3
        lda #4
        ldx #6
        jsr mc_seg
mc_v3:  dec gby
        bpl mc_v2
        dec gbx
        bne mc_v1
        ; the beach: palms, two huts, the pier
        ldx #30
mc_palm:
        jsr rand16
        and #$7e
        cmp #MAPH-1
        bcs mc_pn
        cmp #BOATY
        beq mc_pn
        ora #>MAP
        sta mrow+1
        jsr rand16
        and #2
        clc
        adc #SANDX+1
        tay
        lda (mrow),y
        cmp #F_SAND
        bne mc_pn
        lda #$80+12
        sta (mrow),y
mc_pn:  dex
        bne mc_palm
        lda #$8f
        sta MAP+20*256+SANDX+1
        sta MAP+52*256+SANDX+1
        ldy #BOATX
        lda #F_PIER
mc_pier:
        sta MAP+BOATY*256,y
        dey
        cpy #SANDX+3
        bcs mc_pier
        rts
; Carry set when the cell to the west or to the east of the street part at gx0 (row mrow) is free.
mc_open:
        ldy gx0
        dey
        lda (mrow),y
        bpl mo_y
        tya
        clc
        adc #5
        tay
        lda (mrow),y
        bpl mo_y
        clc
        rts
mo_y:   sec
        rts
; A part of a street gets a building: pavement at its two ends (A, X = the size with the ends), then the building.
mc_seg: sta gw
        stx gh
        lda #F_PAVE
        jsr frect
        lda gw
        cmp #6
        bne ms1
        inc gx0
        bne ms2
ms1:    inc gy0
ms2:    lda #4
        sta gw
        sta gh
        jsr rand16
        and #15
        tay
        lda tmod,y
        jmp frect
mc_nocr:
        lda (mrow),y
        cmp #F_CROSS
        bne mc_nc1
        lda #F_PAVE
        sta (mrow),y
mc_nc1: rts

; One block at gbx, gby: a building, two buildings, a building with a small square, a park or a square with a tower.
block:  lda gbx
        sta gx0
        lda gby
        sta gy0
        lda #4
        sta gw
        sta gh
        jsr rand16
        and #15
        tay
        lda tmod,y
        sta tmp3
        jsr rand16
        and #15
        tay
        lda tmod,y
        sta tmp4
        jsr rand16
        and #15
        cmp #2
        bcc bk_park
        beq bk_plaza
        pha
        lda tmp3
        jsr frect
        pla
        cmp #9
        bcs bk_x
        cmp #5
        bcc bk_cut
        cmp #7
        bcc bk_v
        lda #2                      ; two buildings: north and south
        sta gh
        lda tmp4
        jmp frect
bk_v:   lda #2                      ; west and east
        sta gw
        lda tmp4
        jmp frect
bk_cut: lda #2                      ; a small square at a corner
        sta gw
        sta gh
        jsr rand16
        and #2
        clc
        adc gx0
        sta gx0
        jsr rand16
        and #2
        clc
        adc gy0
        sta gy0
        lda #F_PAVE
        jmp frect
bk_park:
        lda #F_GRASS
        jsr frect
        lda #$80+12                 ; trees in the middle
        bne bk_in
bk_plaza:
        lda #F_PAVE
        jsr frect
        lda #$86                    ; a tower
bk_in:  inc gx0
        inc gy0
        ldx #2
        stx gw
        stx gh
        jmp frect
bk_x:   rts

; Fills the rectangle gx0, gy0, gw, gh with A.
frect:  sta tmp
        lda gy0
        ora #>MAP
        sta mrow+1
        ldx gh
fr_r:   ldy gx0
        lda gw
        sta tmp2
        lda tmp
fr_c:   sta (mrow),y
        iny
        dec tmp2
        bne fr_c
        inc mrow+1
        dex
        bne fr_r
        rts

; Entity X on a lane: its direction is that of the lane.
lanedir:
        lda exh,x
        and #7
        cmp #2
        beq ld_s
        cmp #3
        beq ld_n
        lda eyh,x
        and #7
        cmp #3
        beq ld_e
        lda #2
        .byte $2c
ld_e:   lda #0
        .byte $2c
ld_s:   lda #1
        .byte $2c
ld_n:   lda #3
        sta edir,x
        rts

cls1:   .byte 0, 1, 2, 2, 1, 0, 0, 0          ; x & 7 -> 0 block, 1 pavement, 2 lane
cls3:   .byte 0, 3, 6, 6, 3, 0, 0, 0          ; y & 7 -> the same * 3
cellt:  .byte $8d, F_PAVE, F_ROAD             ; row of a block
        .byte F_PAVE, F_PAVE, F_CROSS         ; row of a pavement
        .byte F_ROAD, F_CROSS, F_ROAD         ; row of a lane
coast:  .byte 91, 91, 90, 89, 89, 90, 91, 91  ; the first column of the sea, for y / 4 & 7
tmod:   .byte $82, $83, $84, $85, $86, $87, $88, $89, $8a, $8b, $82, $84, $86, $88, $8a, $85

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
        ; the floor under the player
        ldy pxc
        lda pyc
        ora #>MAP
        sta mrow+1
        lda (mrow),y
        cmp zone
        beq zn1
        sta zone
        cmp #F_SAND
        bne zn1
        lda #<msg_beach
        ldy #>msg_beach
        jsr message
zn1:    lda joy
        sta joyold
        lda keys
        sta keysold
        jsr readjoy

        lda entt
        beq ct_sp
        jmp entering
ct_sp:  ; SPACE: into or out of a car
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
        jsr turnamt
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

walktab: .byte 0, 18, 36, 54, 72, 90, 108
backtab: .byte 0, 11, 22, 33, 44, 55, 66

; A = the angle to turn in this frame. The first frame of a turn is one step (1/256 circle), then one step for
; each tick, and after 12 ticks one and a half.
turnamt:
        lda joy
        and #$0c
        bne +
        sta turnt
        rts
+:      lda turnt
        bne +
        inc turnt
        lda #1
        rts
+:      cmp #12
        bcs ta_fast
        adc dt
        sta turnt
        lda dt
        rts
ta_fast:
        lda dt
        lsr
        clc
        adc dt
        rts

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
        jsr turnamt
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
        bmi mpxblock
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
        bmi mpyblock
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
        beq uc0
        jmp leavecar
uc0:    ldx nearcar
        bne uc1
        rts
uc1:    dex                         ; the player goes to the car: 6 frames, then it sits in it
        stx entcar
        lda #6
        sta entt
        jmp sfx_car

; The player moves half of the way to the car in each frame.
entering:
        ldx entcar
        lda etype,x
        beq en_off                  ; the car is gone
        dec entt
        beq en_in
        sec
        lda exl,x
        sbc pxf
        sta tmp
        lda exh,x
        sbc pxc
        cmp #$80
        ror
        ror tmp
        sta tmp2
        clc
        lda pxf
        adc tmp
        sta pxf
        lda pxc
        adc tmp2
        sta pxc
        sec
        lda eyl,x
        sbc pyf
        sta tmp
        lda eyh,x
        sbc pyc
        cmp #$80
        ror
        ror tmp
        sta tmp2
        clc
        lda pyf
        adc tmp
        sta pyf
        lda pyc
        adc tmp2
        sta pyc
        rts
en_off: sta entt
        rts
en_in:  lda etype,x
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
        jsr dashon
        jsr sfx_car
        pla
        cmp #T_TRAFFIC
        bne en_own
        ; the car had a driver: that is a crime. The driver stands in the street (when an entry is free).
        ldx #NENT-1
en_d1:  lda etype,x
        beq en_d2
        dex
        cpx #NENT-5
        bne en_d1
        beq en_d3
en_d2:  lda #T_PED
        sta etype,x
        lda #1
        sta ehp,x
        lda #8
        sta ecol,x
        lda pxc
        sta exh,x
        lda pyc
        sta eyh,x
        lda #$80
        sta exl,x
        sta eyl,x
        lda #0
        sta evis,x
en_d3:  jsr addheat
        lda #<msg_jack
        ldy #>msg_jack
        jmp message
en_own: lda #<msg_drive
        ldy #>msg_drive
        jmp message

; The dashboard: rows 16-19 are not part of the view while the player drives. The interrupt starts the text mode
; above them (splitln), thus all characters and 16 colours are available there.
dashon: lda #16
        sta vbot
        lda #178
        sta splitln
        jsr clrview
        ldx #39
da1:    lda #$e0                    ; the bonnet, in the colour of the car
        sta SCREEN+16*40,x
        lda dashedge,x              ; its lower edge
        sta SCREEN+17*40,x
        lda carcol
        sta COLOR+16*40,x
        sta COLOR+17*40,x
        lda #$e0                    ; the panel
        sta SCREEN+18*40,x
        sta SCREEN+19*40,x
        lda #11
        sta COLOR+18*40,x
        sta COLOR+19*40,x
        dex
        bpl da1
        lda #$40
        sta txtor
        lda #<dash1
        ldy #>dash1
        jsr print
        lda #<dash2
        ldy #>dash2
        jsr print
        ldx #9
da2:    lda #13
        sta COLOR+18*40+3,x
        sta COLOR+18*40+27,x
        dex
        bpl da2
        rts
dash1:  .byte 18, 3
        .text " 00 KM/H  "
        .byte 0
dash2:  .byte 18, 27
        .text " GEAR: D  "
        .byte 0
dashoff:
        lda #20
        sta vbot
        lda #210
        sta splitln
        jmp clrview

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
        jsr dashoff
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

; Each column keeps the result of its ray: the logarithm of the distance along the ray (craw), the wall (ctype,
; ccl) and the floor under the ray (cfl1-3 the distances of the changes, cTa and cTb the types). The correction
; for the column (fishc) is applied when the column is drawn. Thus:
; - the player turns and stays at its place: the columns move sideways, and only the new columns at the edge
;   need a ray;
; - the player moves: a ray for each second column. A column between two rays that hit the same wall is
;   interpolated; between different walls it is a copy of the nearer one (cok = 0);
; - the view does not change: the columns with cok = 0 get their ray.
r_mv:   jmp r_move
render:
        lda rdirty
        bne r_mv
        lda pxf
        cmp lpxf
        bne r_mv
        lda pxc
        cmp lpxc
        bne r_mv
        lda pyf
        cmp lpyf
        bne r_mv
        lda pyc
        cmp lpyc
        bne r_mv
        sec
        lda pa
        sbc lpa
        beq r_fine
        sta tmp4                    ; the turn in columns, signed
        bpl r_t1
        eor #$ff
        clc
        adc #1
r_t1:   cmp #16
        bcs r_mv
        jmp turnview
r_fine: lda #8                      ; rays for columns that are copies: 8 in a frame at most
        sta rfn
        ldx #39
rf1:    lda cok,x
        bne rf2
        stx col
        jsr castcol
        ldx col
        dec rfn
        beq rf_x
rf2:    dex
        bpl rf1
rf_x:   rts

; The view turned by tmp4 columns.
turnview:
        lda pa
        sta lpa
        inc noshade
        lda tmp4
        bmi tv_left
        tay                         ; to the right: column c takes the ray of column c + turn
        ldx #0
tv_r:   jsr tv_copy
        inx
        iny
        cpy #40
        bne tv_r
tv_rc:  stx col
        jsr castcol
        ldx col
        inx
        cpx #40
        bne tv_rc
        beq tv_all
tv_left:
        eor #$ff
        clc
        adc #1
        sta tmp4
        ldx #39
        sec
        lda #39
        sbc tmp4
        tay
tv_l:   jsr tv_copy
        dex
        dey
        bpl tv_l
tv_lc:  stx col
        jsr castcol
        ldx col
        dex
        bpl tv_lc
tv_all: dec noshade
        lda #39
        sta col
tv_s:   jsr colshade
        dec col
        bpl tv_s
        rts
tv_copy:
        lda craw,y
        sta craw,x
        lda cok,y
        sta cok,x
tv_cp2: lda ctype,y
        sta ctype,x
        lda ccl,y
        sta ccl,x
        lda cfl1,y
        sta cfl1,x
        lda cfl2,y
        sta cfl2,x
        lda cfl3,y
        sta cfl3,x
        lda cTa,y
        sta cTa,x
        lda cTb,y
        sta cTb,x
        rts

; Column X between the rays of the columns X - 2 and X + 2. Carry clear: the column is interpolated (cok = 0:
; it gets its own ray when the view stands still). Carry set: the rays are different, the column needs a ray.
mid4:   lda ctype-2,x
        cmp ctype+2,x
        bne m4_no
        lda ccl-2,x
        cmp ccl+2,x
        bne m4_no
        lda cTa-2,x
        cmp cTa+2,x
        bne m4_no
        lda cTb-2,x
        cmp cTb+2,x
        bne m4_no
        sec
        lda craw-2,x
        sbc craw+2,x
        bcs m4_1
        eor #$ff
        adc #1
m4_1:   cmp #24
        bcs m4_no
        ; the floor: each change is in both rays or in none
        lda cfl1-2,x
        beq m4_a0
        ldy cfl1+2,x
        beq m4_no
        clc
        adc cfl1+2,x
        ror
        bne m4_a1
m4_a0:  ldy cfl1+2,x
        bne m4_no
m4_a1:  sta cfl1,x
        lda cfl2-2,x
        beq m4_b0
        ldy cfl2+2,x
        beq m4_no
        clc
        adc cfl2+2,x
        ror
        bne m4_b1
m4_no:  sec
        rts
m4_b0:  ldy cfl2+2,x
        bne m4_no
m4_b1:  sta cfl2,x
        lda cfl3-2,x
        beq m4_c0
        ldy cfl3+2,x
        beq m4_no
        clc
        adc cfl3+2,x
        ror
        bne m4_c1
m4_c0:  ldy cfl3+2,x
        bne m4_no
m4_c1:  sta cfl3,x
        clc
        lda craw-2,x
        adc craw+2,x
        ror
        sta craw,x
        lda ctype-2,x
        sta ctype,x
        lda ccl-2,x
        sta ccl,x
        lda cTa-2,x
        sta cTa,x
        lda cTb-2,x
        sta cTb,x
        lda #0
        sta cok,x
        clc
        rts

; Column X between two columns with a ray.
derive: lda ctype-1,x
        cmp ctype+1,x
        bne dq_copy
        lda ccl-1,x
        cmp ccl+1,x
        bne dq_copy
        sec
        lda craw-1,x
        sbc craw+1,x
        bcs dq1
        eor #$ff
        adc #1
dq1:    cmp #14
        bcs dq_copy
        cmp #7                      ; the same wall: the distance between the two. With a large step the
        lda #0                      ; column gets its own ray when the view stands still
        sta dqc
        bcs dq1b
        lda #1
dq1b:   sta cok,x
        clc
        lda craw-1,x
        adc craw+1,x
        ror
        sta craw,x
        txa
        tay
        dey
        jsr tv_cp2
        jmp dq_fl
dq_copy:
        lda #0                      ; not the same wall: a copy of a neighbour, for now. It is the neighbour
        sta cok,x                   ; with the wall that the column had (thus an edge does not go back and
        lda #1                      ; forth), else the nearer one
        sta dqc
        txa
        tay
        dey
        lda ctype,x
        cmp ctype-1,x
        bne dq_r
        lda ccl,x
        cmp ccl-1,x
        bne dq_r
        lda ctype,x                 ; the left one has it. The right one also: the nearer one
        cmp ctype+1,x
        bne dq2
        lda ccl,x
        cmp ccl+1,x
        bne dq2
        beq dq_n
dq_r:   lda ctype,x
        cmp ctype+1,x
        bne dq_n
        lda ccl,x
        cmp ccl+1,x
        beq dq_r2
dq_n:   lda craw-1,x
        cmp craw+1,x
        bcc dq2
dq_r2:  iny
        iny
dq2:    lda craw,y
        sta craw,x
        jsr tv_cp2
        ; the same floors on the two sides: each change is in the middle of the two
dq_fl:  lda cTa-1,x
        cmp cTa+1,x
        bne dq_x
        lda cTb-1,x
        cmp cTb+1,x
        bne dq_x
        lda cfl1-1,x
        beq dq_x
        ldy cfl1+1,x
        beq dq_x
        clc
        adc cfl1+1,x
        ror
        sta cfl1,x
        lda cfl2-1,x
        beq dq_x
        ldy cfl2+1,x
        beq dq_x
        clc
        adc cfl2+1,x
        ror
        sta cfl2,x
        lda cfl3-1,x
        beq dq_x
        ldy cfl3+1,x
        beq dq_x
        clc
        adc cfl3+1,x
        ror
        sta cfl3,x
dq_x:   rts

r_move: lda #0
        sta rdirty
        sta noshade
        sta wonly
        lda #256-FAR
        sta foff
        lda pxf
        sta lpxf
        lda pxc
        sta lpxc
        lda pyf
        sta lpyf
        lda pyc
        sta lpyc
        lda pa
        sta lpa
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

        ; a ray for each fourth column and for the columns 38 and 39
        lda #39
        sta col
        jsr castcol
        lda #38
        sta col
        jsr castcol
        lda #36
        sta col
r_p0:   jsr castcol
        sec
        lda col
        sbc #4
        sta col
        bcs r_p0
        ; the columns in the middle: interpolated when the two rays hit the same wall over the same floor,
        ; else a ray
        lda #34
        sta col
r_p1:   ldx col
        jsr mid4
        bcs r_p1c
        jsr colshade
        jmp r_p1n
r_p1c:  jsr castcol
r_p1n:  sec
        lda col
        sbc #4
        sta col
        bcs r_p1
        ; the odd columns from their neighbours
        lda #37
        sta col
r_p2:   ldx col
        jsr derive
        lda dqc
        beq r_p2s
        lda col                     ; between two walls, one of them near: in each second frame a short ray
        lsr                         ; that finds the near wall or goes past it
        eor fcount
        lsr
        bcs r_p2s
        ldy #2
        lda craw-1,x
        cmp craw+1,x
        bcc r_p2e
        lda craw+1,x
        ldy #0
r_p2e:  cmp #NEARLOG
        bcs r_p2s
        sty efar
        lsr
        lsr
        tay
        lda capoff,y
        sta foff
        inc wonly
        jsr castcol
        dec wonly
        lda #256-FAR
        sta foff
        bne r_p2n
r_p2s:  jsr colshade
r_p2n:  dec col
        dec col
        bpl r_p2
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
        sta stepx2
        MULSIDE xp, dxl, dxh, sxl, sxh
        jmp xdone
xneg:   lda #$88                    ; DEY
        sta stepx
        sta stepx2
        MULSIDE xn, dxl, dxh, sxl, sxh
xdone:  lda sgny,x
        bmi yneg
        lda #$e6                    ; INC zp
        sta stepy
        sta stepy2
        MULSIDE yp, dyl, dyh, syl, syh
        jmp ydone
yneg:   lda #$c6                    ; DEC zp
        sta stepy
        sta stepy2
        MULSIDE yn, dyl, dyh, syl, syh
ydone:
        ldy pxc
        lda pyc
        ora #>MAP
        sta mrow+1
        lda (mrow),y                ; the floor under the player is the nearest floor of the column
        sta fcur
        sta fty
        lda #0
        sta fn
        ; The distances to the next crossing in x and in y get an offset: the addition has a carry when a
        ; crossing is FAR cells away, and the ray ends there.
        clc
        lda sxh
        adc foff
        bcc bi1
        lda #$ff
        sta sxl
bi1:    sta sxh
        clc
        lda syh
        adc foff
        bcc bi2
        lda #$ff
        sta syl
bi2:    sta syh
        ldx wonly
        beq bi2f
        jmp bi3
bi2f:   cmp sxh
        bcc stepy
        bne stepx
        lda syl
        cmp sxl
        bcc stepy
        bcs stepx

; The floor changes at this crossing: the distance and the new type go into the list.
fchx:   sta fcur
        ldx sxh
        cpx #256-FAR+1
        bcc fcx0
        ldx fn
        sta fty+1,x
        lda sxl
        sta fdl,x
        lda sxh
        cmp #256-FAR+FLOORFAR
        bcs fcx8                    ; far away: this is the last entry, at the largest distance of the list
        sta fdh,x
        inx
        stx fn
        cpx #3                      ; the list is full: the loop without the floor
        bcs fcx9
        sec
        bcs fnx
fcx8:   lda #256-FAR+FLOORFAR-1
        sta fdh,x
        inc fn
fcx9:   jmp fnx2
fcx0:   ldx fn                      ; nearer than one cell: that is below the view
        sta fty,x
        sec
        bcs fnx
hitx:   and #$7f
        sta wtype
        tax
        lda wcol0,x
        sta wcl
        ldx col
        sta ccl,x
        sec
        lda sxh
        sbc foff
        tay
        lda sxl
        jmp gotdist

; The loop: one step to the nearer crossing. The carry is set at each addition (the tables have distance - 1).
stepx:  iny
        lda (mrow),y
        bmi hitx
        cmp fcur
        bne fchx
fnx:    lda sxl
        adc dxl
        sta sxl
        lda sxh
        adc dxh
        bcs farx
        sta sxh
        cmp syh
        bcc stepx
        bne stepy
        lda sxl
        cmp syl
        bcc stepx
stepy:  inc mrow+1
        lda (mrow),y
        bmi hity
        cmp fcur
        bne fchy
fny:    lda syl
        adc dyl
        sta syl
        lda syh
        adc dyh
        bcs fary
        sta syh
        cmp sxh
        bcc stepy
        bne stepx
        lda syl
        cmp sxl
        bcc stepy
        bcs stepx
farx:   lda #$ff                    ; no crossing in x nearer than FAR
        sta sxl
        sta sxh
        cmp syh
        bne stepy
        jmp hitfar
fary:   lda #$ff
        sta syl
        sta syh
        cmp sxh
        bne stepx
        jmp hitfar
hity:   and #$7f
        sta wtype
        tax
        lda wcol1,x
        sta wcl
        ldx col
        sta ccl,x
        sec
        lda syh
        sbc foff
        tay
        lda syl
        jmp gotdist
fchy:   sta fcur
        ldx syh
        cpx #256-FAR+1
        bcc fcy0
        ldx fn
        sta fty+1,x
        lda syl
        sta fdl,x
        lda syh
        cmp #256-FAR+FLOORFAR
        bcs fcy8
        sta fdh,x
        inx
        stx fn
        cpx #3
        bcs fcy9
        sec
        jmp fny
fcy8:   lda #256-FAR+FLOORFAR-1
        sta fdh,x
        inc fn
fcy9:   jmp fny2
fcy0:   ldx fn
        sta fty,x
        sec
        jmp fny

; The same loop without the floor, for the part of the ray where the floor is not drawn. The carry is not
; always set here: the distance is too short by 1/256 cell for some steps, which cannot be seen.
stepx2: iny
        lda (mrow),y
        bmi hitx2
fnx2:   lda sxl
        adc dxl
        sta sxl
        lda sxh
        adc dxh
        bcs farx2
        sta sxh
        cmp syh
        bcc stepx2
        bne stepy2
        lda sxl
        cmp syl
        bcc stepx2
stepy2: inc mrow+1
        lda (mrow),y
        bmi hity2
fny2:   lda syl
        adc dyl
        sta syl
        lda syh
        adc dyh
        bcs fary2
        sta syh
        cmp sxh
        bcc stepy2
        bne stepx2
        lda syl
        cmp sxl
        bcc stepy2
        bcs stepx2
hitx2:  jmp hitx
hity2:  jmp hity
bi3:    cmp sxh                     ; the wall only: the loop without the floor
        bcc stepy2
        bne bi3x
        lda syl
        cmp sxl
        bcc stepy2
bi3x:   jmp stepx2
farx2:  lda #$ff
        sta sxl
        sta sxh
        cmp syh
        bne stepy2
        beq hitfar
fary2:  lda #$ff
        sta syl
        sta syh
        cmp sxh
        bne stepx2

hitfar: ldx wonly
        bne hf_w
        lda #W_FAR                  ; nothing nearer than FAR: the skyline
        sta wtype
        lda wcol0+W_FAR
        sta wcl
        ldx col
        sta ccl,x
        lda #FARLOG
        jmp gotlog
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
gotlog: sta tmp2
        ldx wonly
        beq gl_all
        ldx col                     ; the wall only: the floor of the column stays, and cok stays 0
        sta craw,x
        lda wtype
        sta ctype,x
        jmp gl_x
hf_w:   ldx col                     ; a wall-only ray went past the near wall: the wall of the other neighbour
        clc
        txa
        adc efar
        tay
        dey
        lda craw,y
        sta craw,x
        lda ctype,y
        sta ctype,x
        lda ccl,y
        sta ccl,x
        jmp gl_x
gl_all: ; the floor: the types after the last change are the last type
        ldx fn
        lda fty,x
        cmp #F_CROSS                ; the last floor of the list goes on to the wall. A crossing never does:
        bne gl_t1                   ; beyond the list it is road
        lda #F_ROAD
        sta fty,x
gl_t1:  cpx #3
        bcs gl_t2
        inx
        sta fty,x
        bne gl_t1
gl_t2:  ldx col
        lda fty+1
        asl
        asl
        asl
        ora fty
        sta cTa,x
        lda fty+3
        asl
        asl
        asl
        ora fty+2
        sta cTb,x
        lda tmp2
        sta craw,x
        lda wtype
        sta ctype,x
        lda #1
        sta cok,x
        ; the distance of each change of the floor as a logarithm (1 to 8 cells)
        lda fn
        bne gl_f1
        sta cfl1,x
        sta cfl2,x
        sta cfl3,x
        beq gl_x
gl_f1:  sec
        lda fdh
        sbc #256-FAR
        tay
        lda fdl
        lsr
        lsr
        lsr
        ora hi5,y
        tay
        lda logF,y
        sta cfl1,x
        lda fn
        cmp #2
        bcs gl_f2
        lda #0
        sta cfl2,x
        sta cfl3,x
        beq gl_x
gl_f2:  lda fdh+1
        sbc #256-FAR
        tay
        lda fdl+1
        lsr
        lsr
        lsr
        ora hi5,y
        tay
        lda logF,y
        sta cfl2,x
        lda fn
        cmp #3
        bcs gl_f3
        lda #0
        sta cfl3,x
        beq gl_x
gl_f3:  lda fdh+2
        sbc #256-FAR
        tay
        lda fdl+2
        lsr
        lsr
        lsr
        ora hi5,y
        tay
        lda logF,y
        sta cfl3,x
gl_x:   lda noshade
        beq colshade
        rts

; Draws column col from the result of its ray.
colshade:
        ldx col
        lda ctype,x
        sta wtype
        lda ccl,x
        sta wcl
        sec
        lda craw,x
        sbc fishc,x
        bcs cs1
        lda #0
cs1:    sta zlog,x
        lda cfl1,x
        bne cs1a
        sta nR                      ; no change of the floor in this column
        sta nR+1
        beq cs4
cs1a:   sec
        sbc fishf,x
        tay
        lda fytab,y
cs2:    sta nR
        lda cfl2,x
        beq cs3
        sec
        sbc fishf,x
        tay
        lda fytab,y
cs3:    sta nR+1
        lda cfl3,x
        beq cs4
        sec
        sbc fishf,x
        tay
        lda fytab,y
cs4:    sta nR+2
        lda cTa,x
        sta nTa
        lda cTb,x
        sta nTb
        lsr
        lsr
        lsr
        sta fty+3
        ; fall through

; Column col: heights from zlog and wtype, then draw the wall and the floor. Colour in wcl, floor in nR, nTa, nTb, fty.
shade:  ldx col
        ldy zlog,x
        sty tmp
        clc
        lda hhtab,y
        adc #HORIZON
        ldx fty+3                   ; the floor at the wall
        ldy febg,x
        bne sh1
        adc #4                      ; this floor has no edge character: the wall ends at a row
        and #$f8
sh1:    sta ybot
        lda tmp
        ldx wtype
        sec
        sbc hlog,x
        bcs sh2
        lda #0
sh2:    tay
        lda #HORIZON
        sec
        sbc hhtab,y
        cpx #W_SEA
        bne sh3
        lda #HORIZON                ; the sea is flat: from the horizon down to the shore
sh3:    sta ytop
        lda wchar,x
        sta wch
        ldx col
        lda #0
        sta fchg
        ; the same wall as in the previous frame: nothing to draw
        lda wch
        cmp prevch,x
        bne sh_draw
        lda ytop
        cmp prevyt,x
        bne sh_draw
        lda ybot
        cmp prevyb,x
        bne sh_draw
        lda wcl
        cmp prevcl,x
        bne sh_draw
        ldy ybot                    ; (botrow)
        lda ypart,y
        sta pb
        lda yrow,y
        cmp vbot
        bcc sh4
        lda #0
        sta pb
        lda vbot
sh4:    sta rb
        jmp floor
sh_draw:
        lda ytop
        sta prevyt,x
        lda ybot
        sta prevyb,x
        inc fchg
        jsr drawcol
        ; fall through

; ---------------------------------------------------------------------------------------------- floor
; The floor of column X below the wall: the edge of the wall, then up to four parts with different floor types.
; Only a column whose floor changed is drawn.
floor:  lda rb
        ldy pb
        beq fl1
        clc
        adc #1
fl1:    sta fs
        lda nTa
        cmp pfTa,x
        bne fl_nw
        lda nTb
        cmp pfTb,x
        bne fl_nw
        lda nR
        eor pfR1,x
        sta fdif
        lda nR+1
        eor pfR2,x
        sta fdif+1
        ora fdif
        sta tmp
        lda nR+2
        eor pfR3,x
        sta fdif+2
        ora tmp
        and #$f8
        bne fl_nw
        ; each change is in the same row as before
        lda fs
        cmp pfFs,x
        beq fl_w
        bcs fl_less
        ldy pfFs,x                  ; the wall is shorter: only the rows that it leaves free are drawn
        sty r1
        sta pfFs,x
        jsr fl_edge
        jsr fl_go
        jmp fl_b
fl_nw:  jmp fl_new
fl_less:
        sta pfFs,x                  ; the wall is longer: it covers its part of the floor
        jsr fl_edge
        jmp fl_b
fl_w:   lda fchg
        beq fl_b
        jsr fl_edge
fl_b:   lda fdif                    ; a change moved inside its row: only its cell is drawn
        ora fdif+1
        ora fdif+2
        bne fl_m
eo_r:   rts
fl_m:   lda nR
        sta pfR1,x
        lda nR+1
        sta pfR2,x
        lda nR+2
        sta pfR3,x
        ; Each change is in the same row as before, thus the colour of its cell is right: only the character.
        lda vbot
        sta r1
        ldy nR
        beq eo_r
        lda yrow,y
        cmp fs
        bcc eo_r
        cmp r1
        bcs eo_1
        sta r1
        lda fdif
        beq eo_1
        lda ylo,y
        sta eo_a+1
        lda yhi,y
        sta eo_a+2
        lda ypart,y
        ldy nTa
        clc
        adc fpbase,y
eo_a:   sta $ffff,x
eo_1:   ldy nR+1
        beq eo_x
        lda yrow,y
        cmp fs
        bcc eo_x
        cmp r1
        bcs eo_2
        sta r1
        lda fdif+1
        beq eo_2
        lda ylo,y
        sta eo_b+1
        lda yhi,y
        sta eo_b+2
        lda nTa
        lsr
        lsr
        lsr
        sta tmp
        lda nTb
        and #7
        asl
        asl
        asl
        ora tmp
        sta tmp
        lda ypart,y
        ldy tmp
        clc
        adc fpbase,y
eo_b:   sta $ffff,x
eo_2:   ldy nR+2
        beq eo_x
        lda yrow,y
        cmp fs
        bcc eo_x
        cmp r1
        bcs eo_x
        lda fdif+2
        beq eo_x
        lda ylo,y
        sta eo_c+1
        lda yhi,y
        sta eo_c+2
        lda ypart,y
        ldy nTb
        clc
        adc fpbase,y
eo_c:   sta $ffff,x
eo_x:   rts
fl_new: lda fs
        sta pfFs,x
        lda nR
        sta pfR1,x
        lda nR+1
        sta pfR2,x
        lda nR+2
        sta pfR3,x
        lda nTa
        sta pfTa,x
        lda nTb
        sta pfTb,x
        jsr fl_edge
fl_all: lda vbot
        sta r1
; Rows fs .. r1-1, from the bottom: part Y is the floor fty+Y from its change (line nR+Y) down. The cell with the
; change has both floors: the upper lines are the farther floor. The wall colour wcl is lost.
fl_go:  lda nTa
        and #7
        sta fty
        lda nTa
        lsr
        lsr
        lsr
        sta fty+1
        lda nTb
        and #7
        sta fty+2
        ldy #0
fl_s:   sty tmp2
        cpy #3
        beq fl_last
        lda nR,y
        beq fl_last                 ; no more changes: this floor goes on to the wall
        tay
        lda yrow,y
        cmp fs
        bcc fl_last                 ; the change is behind the wall
        cmp r1
        bcs fl_s2                   ; below the rows to draw, or in the cell of the change before
        sta fr
        tay
        iny
        cpy r1
        bcs fl_c2
        sty r0
        jsr fl_fill
fl_c2:  ldy tmp2                    ; the two floors of the cell, packed: near + 8 * far
        beq fl_p0
        dey
        beq fl_p1
        ldy nTb
        bpl fl_p
fl_p0:  ldy nTa
        bpl fl_p
fl_p1:  lda nTa
        lsr
        lsr
        lsr
        sta tmp
        lda nTb
        and #7
        asl
        asl
        asl
        ora tmp
        tay
fl_p:   sty tmp3
        lda fpcol,y
        sta wcl
        ldy tmp2
        lda nR,y
        and #7                      ; the number of upper lines with the farther floor
        ldy tmp3
        clc
        adc fpbase,y
        ldy fr
        jsr putcell
        lda fr
        sta r1
fl_s2:  ldy tmp2
        iny
        bne fl_s
fl_last:
        lda fs
        cmp r1
        bcs fl_x
        sta r0
fl_fill:
        ldy tmp2
        lda fty,y
        tay
        sty tmp3
        lda fco,y
        beq ff1
        jsr fillcol
        ldy tmp3
ff1:    lda fch,y
        jmp fillchar
fl_x:   rts
; the last row of the wall: its upper part is wall, below is the floor
fl_edge:
        lda pb
        beq fe_x
        ldy fty+3
        clc
        adc febg,y
        ldy rb
        jmp putcell
fe_x:   rts

; rb, pb: the row and the part of the lower edge of the wall, inside the view.
botrow: ldy ybot
        lda ypart,y
        sta pb
        lda yrow,y
        cmp vbot
        bcc br1
        lda #0
        sta pb
        lda vbot
br1:    sta rb
        rts

; ---------------------------------------------------------------------------------------------- column
; Draws the wall of column X from pixel row ytop to ybot, character wch, colour wcl.
drawcol:
        ldy ytop
        lda yrow,y
        sta rt
        lda ypart,y
        sta pt
        jsr botrow
        ; sky where the wall was
        lda prevrt,x
        cmp rt
        bcs dc1
        sta r0
        lda rt
        sta r1
        lda #0
        jsr fillchar
dc1:    lda rt
        sta prevrt,x
        ; top edge
        lda pt
        beq dc2
        ldy rt
        jsr putcell             ; A = part = character 1..7
        inc rt
dc2:    ; wall body: rows rt .. rb-1. With the same look as in the previous frame only the rows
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
        bcc dc3
        lda rb
dc3:    sta r1
        lda rt
        cmp r1
        bcs dc4
        sta r0
        jsr fillboth
dc4:    lda prevbb,x
        cmp rt
        bcs dc5
        lda rt
dc5:    sta r0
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
        bcs dc6
        lda rt
dc6:    sta prevbb,x
        lda wch
        sta prevch,x
        lda wcl
        sta prevcl,x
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
        ldy r0
        lda row3,y
        sta fc_j+1
        sta fc_k+1
        ldy r1
        cpy #20
        bcs fc_e                ; to the last row: the sequence ends there
        lda row3,y
        tay
        lda #$60
        sta charseq,y
fc_a:   lda #0
fc_j:   jsr charseq
        lda #$9d
        sta charseq,y
        rts
fc_e:   lda fc_a+1
fc_k:   jmp charseq

fillcol:
        sta fl_a+1
        ldy r0
        lda row3,y
        sta fl_j+1
        sta fl_k+1
        ldy r1
        cpy #20
        bcs fl_e
        lda row3,y
        tay
        lda #$60
        sta colseq,y
fl_a:   lda #0
fl_j:   jsr colseq
        lda #$9d
        sta colseq,y
        rts
fl_e:   lda fl_a+1
fl_k:   jmp colseq

; ============================================================================================== entities
entities:
        lda #0
        sta npolice
        sta nearcar
        lda fcount                  ; the far cases are examined in each fourth frame: the nearest case
        and #3                      ; is found again then
        bne en_k
        sta ncase
        lda #255
        sta ncdist
en_k:   ldx #NENT-1
eloop:  stx ei
        ldy etype,x
        bne el_a
el_sk:  jmp enext
el_a:   ; An entity more than 12 cells away is examined in each fourth frame only (the police always: they
        ; come to the player). Cases and the boat all in the same frame, the others in turn.
        lda slow,y
        beq el_go
        sec
        lda exh,x
        sbc pxc
        bcs el_b
        eor #$ff
el_b:   cmp #12
        bcs el_far
        sec
        lda eyh,x
        sbc pyc
        bcs el_c
        eor #$ff
el_c:   cmp #12
        bcc el_go
el_far: lda slow,y
        lsr
        lda fcount
        bcs el_d                    ; slow = 1: all in the same frame
        eor ei
el_d:   and #3
        bne el_sk
el_go:  ; position relative to the player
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
e2:     ; an entity far from the player comes back near the player: the city is never empty
        lda adxh
        cmp #18
        bcs e_far
        lda adyh
        cmp #18
        bcc e_here
e_far:  ldy etype,x
        lda recyc,y
        beq e_here
        cpx #NENT-4                 ; in the entries of the police only the police come back
        bcc e_f1
        cpy #T_POLICE
        beq e_rs
        cpy #T_POLCAR
        beq e_rs
        bne e_rm
e_f1:   cpy #T_PARKED
        bne e_rs
        cpx #13                     ; a car that the player left is removed
        bcc e_rs
e_rm:   lda #0
        sta etype,x
        jmp enext
e_rs:   jsr respawn
        jmp enext
e_here: lda evis,x
        sta wasvis
        lda #0
        sta evis,x
        lda adxh                    ; too far for a sprite: people and cars wait there
        cmp #11
        bcs e_frz
        lda adyh
        cmp #11
        bcc e_beh
e_frz:  ldy etype,x
        lda frz,y
        beq e_beh
        jmp enext
e_beh:  jsr behave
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
        bcc e_oct
        lda fcount
        eor ei
        and #1
        beq e_oct
        lda wasvis
        beq enext
        lda #1
        sta evis,x
        bne enext
e_oct:  ; The direction to the entity as one of 8 sectors of 45 degrees. Only a sector that touches the view
        ; (with a margin for the width of a sprite) is projected: this saves the multiplications.
        lda adxh
        cmp adyh
        bne e_o1
        lda adxl
        cmp adyl
e_o1:   lda #0
        rol
        ldy edyh
        bpl e_o2
        ora #2
e_o2:   ldy edxh
        bpl e_o3
        ora #4
e_o3:   tay
        sec
        lda sect32,y
        sbc pa
        clc
        adc #58
        cmp #84
        bcs enext
eprj:   jsr project
enext:  ldx ei
        dex
        bmi +
        jmp eloop
+:      ; a car with a driver that was taken: a new one comes (not while the player drives: the car that
        ; the player leaves needs a free entry)
        lda incar
        bne e_pol
        ldx #15
ef1:    lda etype,x
        bne ef2
        lda #T_TRAFFIC
        sta etype,x
        jsr respawn
        jmp e_pol
ef2:    dex
        cpx #13
        bcs ef1
e_pol:  ; more police while there is heat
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
slow:   .byte 0, 2, 2, 0, 2, 2, 1, 2, 0, 1          ; by type, see eloop
sect32: .byte 32, 0, 192, 224, 64, 96, 160, 128     ; by dx < 0 (4), dy < 0 (2), |dx| >= |dy| (1): the sector * 32
frz:    .byte 0, 1, 1, 0, 1, 1, 0, 1, 0, 0          ; by type: it stands still while it is too far for a sprite
recyc:  .byte 0, 1, 1, 1, 1, 1, 0, 1, 1, 0      ; by type: people, cars and first aid follow; cases and the boat stay
behtab: .word b_none-1, b_ped-1, b_gang-1, b_gang-1, b_parked-1, b_traffic-1, b_case-1, b_medkit-1, b_polcar-1, b_boat-1

b_none: rts

b_parked:
        lda incar
        bne +
        lda #$c0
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
+:      jsr random                  ; now and then a new direction
        cmp #5
        bcs bp_k
        and #3
        ldx ei
        sta edir,x
bp_k:   ldx ei
        ldy dt
        lda pedspd,y
        sta amount
        inc ewalk                   ; people stay on the pavement and use the crossings
        lda edir,x
        jsr emove
        dec ewalk
        bcc +
        jsr random
        and #3
        ldx ei
        sta edir,x
+:      rts
pedspd: .byte 0, 5, 10, 15, 20, 25, 30

b_traffic:
        ; the player on foot is less than one cell away: the driver stops. Next to the car it can be taken.
        lda incar
        bne bt_go
        lda #$c0
        jsr near
        bcs bt_go
        ldx ei
        inx
        stx nearcar
        rts
bt_go:  ldx ei
        ldy dt
        lda trafspd,y
        sta amount
        ; fall through

; Entity X drives along its lane by amount (less than 128). At the centre of a cell it chooses a direction that
; the lanes permit: ahead, right or left.
drive:  lda edir,x
        and #1
        beq dv_x
        lda eyl,x
        sta tmp
        lda eyh,x
        jmp dv1
dv_x:   lda exl,x
        sta tmp
        lda exh,x
dv1:    sta tmp2
        lda edir,x
        and #2
        bne dv_neg
        clc
        lda tmp
        tay
        adc amount
        sta tmp
        bcc dv_p1
        inc tmp2
        bcs dv_store
dv_p1:  cpy #$80
        bcs dv_store
        cmp #$80
        bcc dv_store
        bcs dv_mid
dv_neg: sec
        lda tmp
        tay
        sbc amount
        sta tmp
        bcs dv_n1
        dec tmp2
        bcc dv_store
dv_n1:  cpy #$81
        bcc dv_store
        cmp #$81
        bcs dv_store
dv_mid: lda #$80
        sta tmp
        jsr dv_store
        ; choose: start with ahead (mostly), right or left
        jsr random
        ldy #0
        cmp #150
        bcc dv_c0
        iny
        cmp #205
        bcc dv_c0
        iny
dv_c0:  sty tmp4
        lda #3
        sta tmp2
dv_c1:  ldy tmp4
        lda edir,x
        clc
        adc dvturn,y
        and #3
        sta tmp3
        jsr laneok
        bcc dv_take
        inc tmp4
        lda tmp4
        cmp #3
        bcc dv_c2
        lda #0
        sta tmp4
dv_c2:  dec tmp2
        bne dv_c1
        lda edir,x                  ; no way: back
        eor #2
        sta tmp3
dv_take:
        lda tmp3
        sta edir,x
        rts
dv_store:
        lda edir,x
        and #1
        beq dv_sx
        lda tmp
        sta eyl,x
        lda tmp2
        sta eyh,x
        rts
dv_sx:  lda tmp
        sta exl,x
        lda tmp2
        sta exh,x
        rts
dvturn: .byte 0, 1, 3
; Carry clear: entity X can drive in direction tmp3 from its cell (the lane goes that way and the next cell is road).
laneok: ldy tmp3
        tya
        lsr
        lda eyh,x
        bcc lo1
        lda exh,x
lo1:    and #7
        cmp lreq,y
        bne lo_no
        clc
        lda eyh,x
        adc ddyt,y
        ora #>MAP
        sta mrow+1
        clc
        lda exh,x
        adc ddxt,y
        tay
        lda (mrow),y
        cmp #F_CROSS+1
        rts
lo_no:  sec
        rts
lreq:   .byte 3, 2, 2, 3
ddxt:   .byte 1, 0, $ff, 0
ddyt:   .byte 0, 1, 0, $ff

; A police car: follows the player while there is heat. It rams the car of the player; next to a player on foot
; it becomes an officer. Without heat it drives away.
b_polcar:
        inc npolice
        lda heat
        bne bp1
        lda wasvis
        bne bp_go
        ldx ei
        sta etype,x             ; A = 0: not in view, it is removed
        rts
bp_go:  ldx ei
        ldy dt
        lda trafspd,y
        sta amount
        lda edir,x
        jmp emove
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
trafspd: .byte 0, 20, 40, 60, 80, 100, 120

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

; Puts entity X on a free cell 7 to 16 cells away from the player: a car on a lane, all others on a pavement.
respawn:
        lda #F_PAVE
        ldy etype,x
        cpy #T_TRAFFIC
        beq rs_r
        cpy #T_POLCAR
        bne rs_w
rs_r:   lda #F_ROAD
rs_w:   sta want
        lda #80
        sta tmp4
rs1:    dec tmp4
        beq rs_hp                   ; no place found: the entity stays
        jsr rand16
        and #$1f
        sec
        sbc #16
        sta tmp
        clc
        adc pxc
        cmp #MAPW
        bcs rs1
        sta tmp2
        jsr rand16
        and #$1f
        sec
        sbc #16
        sta tmp3
        clc
        lda tmp
        adc #6
        cmp #13
        bcs rs2
        clc
        lda tmp3
        adc #6
        cmp #13
        bcc rs1
rs2:    clc
        lda tmp3
        adc pyc
        cmp #MAPH
        bcs rs1
        sta tmp3
        ora #>MAP
        sta mrow+1
        ldy tmp2
        lda (mrow),y
        cmp want
        bne rs1
        ldy #NENT-1                 ; not the cell of another entity
rs_o:   lda etype,y
        beq rs_o1
        lda exh,y
        cmp tmp2
        bne rs_o1
        lda eyh,y
        cmp tmp3
        beq rs1
rs_o1:  dey
        bpl rs_o
        lda tmp2
        sta exh,x
        lda tmp3
        sta eyh,x
        lda #$80
        sta exl,x
        sta eyl,x
        jsr lanedir
rs_hp:  lda #0
        sta evis,x
        lda etype,x
        cmp #T_POLICE
        beq rs_x
        lda #2
        cmp etype,x
        bne rs3
        sta ehp,x
        rts
rs3:    lda #1
        sta ehp,x
rs_x:   rts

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
        bmi em_block
        bne em_y1
        lda ewalk
        bne em_block
em_y1:  lda tmp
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
        bmi em_block
        bne em_x1
        lda ewalk
        bne em_block
em_x1:  lda tmp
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
        ldx #$c0+SH_WHEEL           ; the wheel turns with the joystick
        lda joy
        and #4
        beq sw1
        ldx #$c0+SH_WHEELL
sw1:    lda joy
        and #8
        beq sw2
        ldx #$c0+SH_WHEELR
sw2:    stx SPRPTR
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
        ; the entities in view
        ldx #NENT-1
        ldy #0
sp_c:   lda evis,x
        cmp #1
        bne sp_c1
        txa
        sta vlist,y
        iny
sp_c1:  dex
        bpl sp_c
        sty vn
        ; the nearest first, while there are sprites
sp_next:
        lda #255
        sta bestl
        sta besti
        ldy vn
        beq sp_done
sp_sel: dey
        bmi sp_got
        ldx vlist,y
        bmi sp_sel
        lda elog,x
        cmp bestl
        bcs sp_sel
        sta bestl
        sty besti
        bcc sp_sel
sp_got: ldy besti
        bmi sp_done
        ldx vlist,y
        lda #$ff
        sta vlist,y
        lda #2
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
        ; walk animation
        lda ticks
        and #8
        lsr
        sta tmp4                ; 0 or 4: frame offset
        lda logz
        cmp #121
        bcs dp_a2
        ; big: two sprites
        lda sprn
        cmp #7
        bcs dp_a2
        ; the feet on the ground; nearer than the size of the shape allows, the head at its height
        lda tmp3
        lsr
        lsr
        lsr
        sta tmp
        sec
        lda #HORIZON
        sbc tmp
        sta spy
        clc
        lda #HORIZON-84
        adc tmp3
        cmp spy
        bcs +
        sta spy
+:      lda #22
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
dp_a2:  cmp #147
        bcs dp_b2
        lda #HORIZON-42
        jsr feet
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
dp_b2:  cmp #161
        bcs dp_a
        lda #HORIZON-28
        jsr feet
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
dp_a:   cmp #175
        bcs dp_b
        lda #HORIZON-21
        jsr feet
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
dp_b:   lda #HORIZON-14
        jsr feet
        lda #6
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

; The top of a shape with its lower edge on the ground: A = HORIZON - height. Keeps logz in A.
feet:   clc
        adc tmp3
        sta spy
        lda logz
        rts

de_car: cmp #T_POLCAR
        bne +
        lda ticks               ; the light of a police car: blue and red in turn
        and #8
        beq +
        lda #2
        sta spcol
+:      lda logz
        cmp #121
        bcs dc_b
        lda sprn
        cmp #5
        bcs dc_b
        ; near: four sprites, on the ground
        clc
        lda #HORIZON-84
        adc tmp3
        sta spy
        lda #1
        sta spexp
        lda #48
        sta sphw
        lda #SH_CARB
        sta spshape
        jsr setsprite
        lda #0
        sta sphw                ; the right half: from the centre
        lda #SH_CARB+1
        sta spshape
        jsr setsprite
        clc
        lda spy
        adc #42
        sta spy
        lda #SH_CARB+3
        sta spshape
        jsr setsprite
        lda #48
        sta sphw
        lda #SH_CARB+2
        sta spshape
        jmp setsprite
dc_b:   lda logz
        cmp #147
        bcs dc_c
        clc
        lda #HORIZON-42
        adc tmp3
        sta spy
        lda #1
        sta spexp
        lda #24
        sta sphw
        lda #SH_CAR
        sta spshape
        jmp setsprite
dc_c:   ldy #SH_CAR
        ldx #HORIZON-21
        cmp #174
        bcc dc_d
        iny
        ldx #HORIZON-10
dc_d:   sty spshape
        clc
        txa
        adc tmp3
        sta spy
        lda #0
        sta spexp
        lda #12
        sta sphw
        jmp setsprite

de_pickup:
        cmp #T_BOAT
        bne dk0
        lda logz                    ; the boat, near: the sails and the hull, two sprites
        cmp #165
        bcs db_s
        lda sprn
        cmp #7
        bcs db_s
        clc
        lda #HORIZON-84
        adc tmp3
        sta spy
        lda #1
        sta spexp
        lda #24
        sta sphw
        lda #SH_BOATT
        sta spshape
        jsr setsprite
        clc
        lda spy
        adc #42
        sta spy
        lda #SH_BOATH
        sta spshape
        jmp setsprite
db_s:   lda #T_BOAT
dk0:    ldy #SH_CASE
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
        lda incar
        beq hd_c
        lda #$40                    ; the dashboard: speed and gear
        sta txtor
        lda spd
        ldy #$44                    ; D
        cmp #0
        bpl hd_s1
        eor #$ff
        clc
        adc #1
        ldy #$52                    ; R
hd_s1:  sty SCREEN+18*40+34
        ldx #0
hd_s2:  cmp #10
        bcc hd_s3
        sbc #10
        inx
        bne hd_s2
hd_s3:  ora #$70
        sta SCREEN+18*40+5
        txa
        ora #$70
        sta SCREEN+18*40+4
        lda #$c0
        sta txtor
hd_c:   ldx nearcar
        beq +
        lda #<hud_car
        ldy #>hud_car
        dex
        lda etype,x
        cmp #T_TRAFFIC
        bne hd_c1
        lda #<hud_jack
        ldy #>hud_jack
        jmp print
hd_c1:  lda #<hud_car
        jmp print
+:      lda compass
        asl
        tax
        lda comptab,x
        ldy comptab+1,x
        jmp print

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
        .byte $f0,$f0,$f0,$f0,$f0,$f0,$f0,$f0               ; 23 a crossing: stripes
        .byte $ff,$f7,$ff,$bf,$ff,$fd,$ff,$ef               ; 24 grass
        .byte $ff,$ff,$fb,$ff,$ff,$df,$ff,$ff               ; 25 sand
        .byte $f0,0,0,0,0,0,0,0                             ; 26..32 the near edge of a crossing: n rows of stripes
        .byte $f0,$f0,0,0,0,0,0,0
        .byte $f0,$f0,$f0,0,0,0,0,0
        .byte $f0,$f0,$f0,$f0,0,0,0,0
        .byte $f0,$f0,$f0,$f0,$f0,0,0,0
        .byte $f0,$f0,$f0,$f0,$f0,$f0,0,0
        .byte $f0,$f0,$f0,$f0,$f0,$f0,$f0,0
        .byte 0,$f0,$f0,$f0,$f0,$f0,$f0,$f0                 ; 33..39 its far edge: the upper n rows are road
        .byte 0,0,$f0,$f0,$f0,$f0,$f0,$f0
        .byte 0,0,0,$f0,$f0,$f0,$f0,$f0
        .byte 0,0,0,0,$f0,$f0,$f0,$f0
        .byte 0,0,0,0,0,$f0,$f0,$f0
        .byte 0,0,0,0,0,0,$f0,$f0
        .byte 0,0,0,0,0,0,0,$f0
        .fill 512-40*8, 0

; Building types 0..15: colour of the faces a ray hits while it moves in x / in y, character, height.
; Type 12 is a tree or a palm, 13 the wall around the city, 14 the sea (W_SEA), 15 a beach hut.
wcol0:  .byte 0, 15, 12, 10,  8, 13, 15,  7,  3, 12, 14, 10,  5, 14, 14, 8
wcol1:  .byte 0, 12, 11,  2,  9,  5, 12,  8, 14, 11,  4,  2,  9, 11, 14, 9
wchar:  .byte 0, 15, 16+128, 18+192, 16+192, 17+128, 19+128, 18+192, 17+192, 16+128, 19+192, 20+192, 21+192, 19, 22, 20+128
; height: 28 * log2(2 * height in cells - 1). 65 is 3 cells, 89 is 5, 109 is 8, 118 is 10.
hlog:   .byte 0, 65, 79, 65, 89, 98, 118, 65, 89, 109, 79, 65, 28, 86, 0, 0

; The status display.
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
hud_jack: .byte 24, 12
        .text "SPACE: HIJACK THIS CAR  "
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

; Floor types: the character, the colour (0: the character has the colour of a background register), the
; character code under the lower edge of a wall (0: none). A cell with two floors: tables fpbase and fpcol.
;               road  crossing  pavement  grass   sand    pier
fch:    .byte   64,   64+23,    128,      192+24, 128+25, 192+18
fco:    .byte   0,    1,        0,        5,      7,      9
febg:   .byte   64+7, 64+7,     128+7,    0,      0,      0

        .include "data.inc"
        .include "tables.inc"
        .assert * < BSS, "the data runs into the variables"
