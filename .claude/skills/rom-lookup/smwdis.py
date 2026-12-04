"""Minimal 65C816 disassembler and search tool for the reference ROM (LoROM,
with a 512-byte copier header). Short output on purpose.

Usage (ROM path from $SMW_ROM, default /mnt/user-data/uploads/SMW/*.smc):
  smwdis.py dis  BANK ADDR [N]      disassemble N instructions (default 30)
  smwdis.py data BANK ADDR [N]      hex dump N bytes (default 16)
  smwdis.py find HEX [BANK]         every address of a byte pattern
  smwdis.py ptrs BANK ADDR N        N little-endian 16-bit pointers of a table
Numbers are hex (BANK 00-0F, ADDR 8000-FFFF), N is decimal.
M/X widths start at 8 bits and follow REP/SEP inside the listing only; if a
listing looks wrong, start it a few bytes later or right after a REP/SEP.
"""
import glob
import os
import sys

_path = os.environ.get("SMW_ROM") or (glob.glob("/mnt/user-data/uploads/SMW/*.smc") + [""])[0]
if not _path or not os.path.exists(_path):
    sys.exit("ROM not found: set SMW_ROM or stage it from the device folder (see SKILL.md)")
d = open(_path, "rb").read()


def off(bank, addr):
    return 0x200 + bank * 0x8000 + (addr - 0x8000)


def addr_of(o):
    o -= 0x200
    return "$%02X:%04X" % (o // 0x8000, o % 0x8000 + 0x8000)
# mnemonic, mode
M={}
ops="""00 BRK imm8
01 ORA dpxi
02 COP imm8
03 ORA sr
04 TSB dp
05 ORA dp
06 ASL dp
07 ORA dpil
08 PHP imp
09 ORA immm
0A ASL imp
0B PHD imp
0C TSB abs
0D ORA abs
0E ASL abs
0F ORA long
10 BPL rel
11 ORA dpiy
12 ORA dpi
13 ORA sriy
14 TRB dp
15 ORA dpx
16 ASL dpx
17 ORA dpily
18 CLC imp
19 ORA absy
1A INC imp
1B TCS imp
1C TRB abs
1D ORA absx
1E ASL absx
1F ORA longx
20 JSR abs
21 AND dpxi
22 JSL long
23 AND sr
24 BIT dp
25 AND dp
26 ROL dp
27 AND dpil
28 PLP imp
29 AND immm
2A ROL imp
2B PLD imp
2C BIT abs
2D AND abs
2E ROL abs
2F AND long
30 BMI rel
31 AND dpiy
32 AND dpi
33 AND sriy
34 BIT dpx
35 AND dpx
36 ROL dpx
37 AND dpily
38 SEC imp
39 AND absy
3A DEC imp
3B TSC imp
3C BIT absx
3D AND absx
3E ROL absx
3F AND longx
40 RTI imp
41 EOR dpxi
42 WDM imm8
43 EOR sr
44 MVP mv
45 EOR dp
46 LSR dp
47 EOR dpil
48 PHA imp
49 EOR immm
4A LSR imp
4B PHK imp
4C JMP abs
4D EOR abs
4E LSR abs
4F EOR long
50 BVC rel
51 EOR dpiy
52 EOR dpi
53 EOR sriy
54 MVN mv
55 EOR dpx
56 LSR dpx
57 EOR dpily
58 CLI imp
59 EOR absy
5A PHY imp
5B TCD imp
5C JML long
5D EOR absx
5E LSR absx
5F EOR longx
60 RTS imp
61 ADC dpxi
62 PER rel16
63 ADC sr
64 STZ dp
65 ADC dp
66 ROR dp
67 ADC dpil
68 PLA imp
69 ADC immm
6A ROR imp
6B RTL imp
6C JMP absi
6D ADC abs
6E ROR abs
6F ADC long
70 BVS rel
71 ADC dpiy
72 ADC dpi
73 ADC sriy
74 STZ dpx
75 ADC dpx
76 ROR dpx
77 ADC dpily
78 SEI imp
79 ADC absy
7A PLY imp
7B TDC imp
7C JMP absxi
7D ADC absx
7E ROR absx
7F ADC longx
80 BRA rel
81 STA dpxi
82 BRL rel16
83 STA sr
84 STY dp
85 STA dp
86 STX dp
87 STA dpil
88 DEY imp
89 BIT immm
8A TXA imp
8B PHB imp
8C STY abs
8D STA abs
8E STX abs
8F STA long
90 BCC rel
91 STA dpiy
92 STA dpi
93 STA sriy
94 STY dpx
95 STA dpx
96 STX dpy
97 STA dpily
98 TYA imp
99 STA absy
9A TXS imp
9B TXY imp
9C STZ abs
9D STA absx
9E STZ absx
9F STA longx
A0 LDY immx
A1 LDA dpxi
A2 LDX immx
A3 LDA sr
A4 LDY dp
A5 LDA dp
A6 LDX dp
A7 LDA dpil
A8 TAY imp
A9 LDA immm
AA TAX imp
AB PLB imp
AC LDY abs
AD LDA abs
AE LDX abs
AF LDA long
B0 BCS rel
B1 LDA dpiy
B2 LDA dpi
B3 LDA sriy
B4 LDY dpx
B5 LDA dpx
B6 LDX dpy
B7 LDA dpily
B8 CLV imp
B9 LDA absy
BA TSX imp
BB TYX imp
BC LDY absx
BD LDA absx
BE LDX absy
BF LDA longx
C0 CPY immx
C1 CMP dpxi
C2 REP imm8
C3 CMP sr
C4 CPY dp
C5 CMP dp
C6 DEC dp
C7 CMP dpil
C8 INY imp
C9 CMP immm
CA DEX imp
CB WAI imp
CC CPY abs
CD CMP abs
CE DEC abs
CF CMP long
D0 BNE rel
D1 CMP dpiy
D2 CMP dpi
D3 CMP sriy
D4 PEI dp
D5 CMP dpx
D6 DEC dpx
D7 CMP dpily
D8 CLD imp
D9 CMP absy
DA PHX imp
DB STP imp
DC JML absil
DD CMP absx
DE DEC absx
DF CMP longx
E0 CPX immx
E1 SBC dpxi
E2 SEP imm8
E3 SBC sr
E4 CPX dp
E5 SBC dp
E6 INC dp
E7 SBC dpil
E8 INX imp
E9 SBC immm
EA NOP imp
EB XBA imp
EC CPX abs
ED SBC abs
EE INC abs
EF SBC long
F0 BEQ rel
F1 SBC dpiy
F2 SBC dpi
F3 SBC sriy
F4 PEA abs
F5 SBC dpx
F6 INC dpx
F7 SBC dpily
F8 SED imp
F9 SBC absy
FA PLX imp
FB XCE imp
FC JSR absxi
FD SBC absx
FE INC absx
FF SBC longx"""
for l in ops.splitlines():
    a,b,c=l.split(); M[int(a,16)]=(b,c)
SZ={'imp':0,'imm8':1,'dp':1,'dpx':1,'dpy':1,'dpi':1,'dpxi':1,'dpiy':1,'dpil':1,'dpily':1,'sr':1,'sriy':1,'rel':1,'abs':2,'absx':2,'absy':2,'absi':2,'absxi':2,'absil':2,'rel16':2,'mv':2,'long':3,'longx':3}
FMT={'imp':'','imm8':'#$%s','immm':'#$%s','immx':'#$%s','dp':'$%s','dpx':'$%s,x','dpy':'$%s,y','dpi':'($%s)','dpxi':'($%s,x)','dpiy':'($%s),y','dpil':'[$%s]','dpily':'[$%s],y','sr':'$%s,s','sriy':'($%s,s),y','abs':'$%s','absx':'$%s,x','absy':'$%s,y','absi':'($%s)','absxi':'($%s,x)','absil':'[$%s]','long':'$%s','longx':'$%s,x','mv':'%s'}
def dis(bank,addr,n,m8=True,x8=True):
    pc=addr
    for _ in range(n):
        o=off(bank,pc); op=d[o]; mn,mode=M[op]
        if mode=='immm': sz=1 if m8 else 2
        elif mode=='immx': sz=1 if x8 else 2
        else: sz=SZ[mode]
        arg=d[o+1:o+1+sz]
        h=arg[::-1].hex().upper()
        if mode=='rel':
            v=arg[0]-256 if arg[0]>127 else arg[0]; s="$%04X"%(pc+2+v)
        elif mode=='rel16':
            v=int.from_bytes(arg,'little',signed=True); s="$%04X"%(pc+3+v)
        else: s=FMT[mode]%h if mode!='imp' else ''
        if mn=='REP':
            if arg[0]&0x20: m8=False
            if arg[0]&0x10: x8=False
        if mn=='SEP':
            if arg[0]&0x20: m8=True
            if arg[0]&0x10: x8=True
        print("%02X:%04X  %-12s %s %s"%(bank,pc,d[o:o+1+sz].hex(),mn,s))
        pc+=1+sz
        if mn in('RTS','RTL'): print('---')
def data(bank,addr,n):
    o=off(bank,addr); print("%02X:%04X "%(bank,addr)+' '.join('%02X'%x for x in d[o:o+n]))
def find(pattern, bank=None):
    b = bytes.fromhex(pattern)
    i = 0
    hits = []
    while (i := d.find(b, i)) >= 0:
        if bank is None or (i - 0x200) // 0x8000 == bank:
            hits.append(addr_of(i))
        i += 1
    print(pattern.upper(), " ".join(hits) if hits else "(none)")


def ptrs(bank, addr, n):
    o = off(bank, addr)
    print(" ".join("%04X" % int.from_bytes(d[o + 2 * k:o + 2 * k + 2], "little") for k in range(n)))


if __name__ == "__main__":
    a = sys.argv[1:]
    if not a:
        sys.exit(__doc__)
    cmd = a[0]
    if cmd == "dis":
        dis(int(a[1], 16), int(a[2], 16), int(a[3]) if len(a) > 3 else 30)
    elif cmd == "data":
        data(int(a[1], 16), int(a[2], 16), int(a[3]) if len(a) > 3 else 16)
    elif cmd == "find":
        find(a[1], int(a[2], 16) if len(a) > 2 else None)
    elif cmd == "ptrs":
        ptrs(int(a[1], 16), int(a[2], 16), int(a[3]))
    else:
        sys.exit(__doc__)
