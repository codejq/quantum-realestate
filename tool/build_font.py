import sys
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer
from fontTools.subset import Subsetter, Options
from fontTools.ttLib.scaleUpem import scale_upem
from fontTools.merge import Merger

def arabic(cp):
    return 0x0600<=cp<=0x06FF or 0x0750<=cp<=0x077F or 0x08A0<=cp<=0x08FF or 0xFB50<=cp<=0xFDFF or 0xFE70<=cp<=0xFEFF

def build(weight, out):
    v = TTFont('cairo_var.ttf')
    inst = instancer.instantiateVariableFont(v, {a.axisTag: (weight if a.axisTag == 'wght' else a.defaultValue) for a in v['fvar'].axes})
    inst.save('cairo_static.ttf')
    c = TTFont('cairo_static.ttf')
    keep = [cp for cp in c.getBestCmap() if not arabic(cp) and cp != 0x20]
    o = Options(); o.layout_features = []; o.hinting = False; o.notdef_outline = True; o.name_IDs=['*']
    s = Subsetter(o); s.populate(unicodes=keep); s.subset(c)
    for t in ['GSUB','GPOS','GDEF','STAT','gasp','MVAR','HVAR']:
        if t in c: del c[t]
    scale_upem(c, 2048)
    c.save('cairo_latin.ttf')
    m = TTFont('mothanna_orig.ttf')
    mo = Options(); mo.hinting = False; mo.layout_features=['*']; mo.name_IDs=['*']; mo.notdef_outline=True; mo.glyph_names=True
    ms = Subsetter(mo); ms.populate(unicodes=list(m.getBestCmap())); ms.subset(m)
    for t in ['hdmx','cvt ','fpgm','prep']:
        if t in m: del m[t]
    m.save('mothanna_clean.ttf')
    merged = Merger().merge(['mothanna_clean.ttf','cairo_latin.ttf'])
    merged.save(out)
    f = TTFont(out); cm = f.getBestCmap()
    print(out, len(cm), all(ord(ch) in cm for ch in 'Aa0123456789.,:/%()-+#@'), cm.get(0x627), cm.get(0x41))

build(400, 'Mothanna.ttf')

# Mothanna's space (295/2048 em) runs Latin words together; widen it a little.
f = TTFont('Mothanna.ttf')
f['hmtx']['space'] = (400, 0)
f.save('Mothanna.ttf')
