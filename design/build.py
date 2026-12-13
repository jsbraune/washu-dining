import re
svg=open("washu-logo-onecolor.svg").read()
P=dict((c[-1],d) for c,d in re.findall(r'<path class="([^"]+)" d="([^"]+)"',svg))
RED="#BA0C2F"; DRED="#971B2F"; GRN="#215732"; CORAL="#FF6D6A"; WG="#D7D2CB"
def shield(w, red=RED, grn=GRN):
    return f'<svg viewBox="0 0 56 56" width="{w}" height="{w}"><path fill="{red}" d="{P["d"]}"/><path fill="{grn}" d="{P["c"]}"/></svg>'
def mono_shield(w,c): return shield(w,c,c)
def logo(h, red=RED, grn=GRN, word="#111"):
    return f'<svg viewBox="0 0 231 56" height="{h}" width="{h*231/56:.0f}"><path fill="{red}" d="{P["d"]}"/><path fill="{grn}" d="{P["c"]}"/><path fill="{word}" d="{P["b"]}"/></svg>'
SERIF='ui-serif,Georgia,serif'
places=[("South 40",[("Bear's Den","Open until 12 AM","Lunch · Sizzle, Stacked",1)]),
        ("Danforth",[("DUC Dining","Open until 9 PM","Lunch · Kalamata, Simple Servings, Sizzle",1),("Corner 17","Open until 8 PM","Whispers Café, Olin Library",1),("Kaldi's at Bauer Brew","Closed · opens 8 AM","Bauer Hall",0)]),
        ("The Village",[("Village House","Open until 11 PM","Lunch · Grown, Slices, Spoonful",1)])]
def rows(accent, sub="#6b6b6b", card="#fff", sep="#e6e6e6", hdr="#6b6b6b", hdrfont="system-ui"):
    out=""
    for area,ps in places:
        out+=f'<div style="font:600 11px {hdrfont};letter-spacing:.06em;text-transform:uppercase;color:{hdr};margin:14px 16px 6px">{area}</div><div style="background:{card};border-radius:12px;margin:0 12px">'
        for i,(n,st,d,op) in enumerate(ps):
            dot=GRN if op else "#b5b5b5"
            out+=f'<div style="padding:10px 14px;{"border-top:0.5px solid "+sep+";" if i else ""}display:flex;justify-content:space-between;align-items:center"><div><div style="font:600 15px system-ui;color:#111">{n}</div><div style="font:12px system-ui;color:{sub};margin-top:2px">{d}</div></div><div style="font:500 11px system-ui;color:{"#1d4a2b" if op else "#888"};text-align:right;white-space:nowrap;margin-left:8px"><span style="display:inline-block;width:7px;height:7px;border-radius:4px;background:{dot};margin-right:4px"></span>{st.split(" · ")[0]}<div style="color:#888;font-weight:400">{st.split(" · ")[1] if " · " in st else st.replace("Open ","")}</div></div></div>'
        out+='</div>'
    return out.replace(">Open until 12 AM<",">Open<").replace(">Open until 9 PM<",">Open<").replace(">Open until 8 PM<",">Open<").replace(">Open until 11 PM<",">Open<")
def tabbar(accent):
    items=[("Now","M12 6v6l4 2"),("Halls",""),("Cafés",""),("Search","")]
    s='<div style="position:absolute;bottom:0;left:0;right:0;height:62px;background:rgba(250,250,250,.96);border-top:0.5px solid #ddd;display:flex;justify-content:space-around;padding-top:8px">'
    for i,(t,_) in enumerate(items):
        c=accent if i==0 else "#999"
        s+=f'<div style="text-align:center;font:500 10px system-ui;color:{c}"><div style="width:22px;height:22px;border-radius:6px;border:2px solid {c};margin:0 auto 3px"></div>{t}</div>'
    return s+'</div>'
def phone(inner,label,sub):
    return f'<div style="display:flex;flex-direction:column;align-items:center"><div style="width:320px;height:660px;border-radius:44px;border:10px solid #111;overflow:hidden;position:relative;background:#f2f2f7">{inner}</div><div style="font:600 17px system-ui;margin-top:14px">{label}</div><div style="font:13px system-ui;color:#555;margin-top:4px;width:320px;text-align:center">{sub}</div></div>'
status='<div style="height:40px"></div>'
# A: red header
A=f'<div style="background:{RED};padding-bottom:14px">{status.replace("40px","44px")}<div style="padding:0 16px;display:flex;align-items:center;justify-content:space-between">{logo(26,"#fff","#fff","#fff")}<div style="font:500 13px system-ui;color:#fff;opacity:.9">Dining</div></div><div style="font:700 28px {SERIF};color:#fff;padding:14px 16px 0">Mon · Lunch</div></div>'+rows(RED)+tabbar(RED)
# B: white native
B=f'<div style="background:#fff;height:100%">{status}<div style="padding:4px 16px 0;display:flex;align-items:center;gap:8px">{shield(22)}<div style="font:600 13px system-ui;color:{RED}">WashU Dining</div></div><div style="font:700 30px {SERIF};color:#111;padding:6px 16px 4px">Now</div><div style="font:13px system-ui;color:#666;padding:0 16px">Monday · Lunch</div><div style="display:flex;gap:6px;padding:12px 16px 0">'+"".join(f'<div style="font:500 12px system-ui;padding:5px 11px;border-radius:14px;white-space:nowrap;{"background:"+RED+";color:#fff" if i==0 else "background:#f1f1f1;color:#333"}">{t}</div>' for i,t in enumerate(["Open now","Vegetarian","Halal","No nuts"]))+'</div>'+rows(RED,card="#fafafa",sep="#ececec",hdr=RED)+tabbar(RED)+'</div>'
# C: bold red
hero=f'<div style="background:{RED};padding-bottom:18px">{status}<div style="padding:0 16px">{mono_shield(26,"#fff")}</div><div style="font:700 30px {SERIF};color:#fff;padding:10px 16px 2px">Lunch</div><div style="font:13px system-ui;color:#f5d6dc;padding:0 16px 12px">Monday · 4 places open nearby</div><div style="margin:0 12px;background:{DRED};border-radius:14px;padding:12px 14px"><div style="font:600 11px system-ui;letter-spacing:.06em;color:#f5d6dc">CLOSEST · BEAR\'S DEN</div><div style="font:600 16px system-ui;color:#fff;margin-top:4px">Sizzle · Stacked</div><div style="font:12px system-ui;color:#f5d6dc;margin-top:2px">Open until 12 AM · 3 min walk</div></div></div>'
C=hero+rows(RED,hdr="#6b6b6b")+tabbar(RED)
sw="".join(f'<div style="text-align:center;font:12px system-ui;color:#333"><div style="width:84px;height:56px;border-radius:10px;background:{c};border:{"1px solid #ddd" if c=="#FFFFFF" else "none"}"></div><div style="font-weight:600;margin-top:6px">{n}</div><div style="color:#777">{c}</div><div style="color:#777">{r}</div></div>' for n,c,r in [("WashU Red",RED,"primary"),("Dark Red",DRED,"pressed / depth"),("White","#FFFFFF","surfaces"),("Warm Gray",WG,"dividers, chips"),("WashU Green",GRN,"open status only"),("Coral",CORAL,"red in dark mode")])
def icon(inner,bg,label):
    return f'<div style="text-align:center;font:12px system-ui;color:#333"><div style="width:96px;height:96px;border-radius:22px;background:{bg};display:flex;align-items:center;justify-content:center;border:{"1px solid #ddd" if bg=="#fff" else "none"}">{inner}</div><div style="margin-top:6px">{label}</div></div>'
icons=icon(mono_shield(62,"#fff"),RED,"1 · white shield on red")+icon(shield(62),"#fff","2 · full shield on white")+icon(f'<div style="width:96px;height:96px;border-radius:22px;background:linear-gradient({RED} 0 50%,{DRED} 50%);display:flex;align-items:center;justify-content:center">{mono_shield(62,"#fff")}</div>',"transparent","3 · tone-on-tone red")
splash=f'<div style="width:150px;height:300px;border-radius:24px;border:6px solid #111;background:{RED};display:flex;flex-direction:column;align-items:center;justify-content:center;gap:10px">{logo(30,"#fff","#fff","#fff")}<div style="font:600 13px {SERIF};color:#fff">Dining</div></div>'
html=f'''<html><body style="margin:0;background:#fff;font-family:system-ui;padding:28px 36px">
<div style="font:700 24px {SERIF}">WashU Dining · color options</div>
<div style="display:flex;gap:18px;margin:18px 0 30px">{sw}</div>
<div style="display:flex;gap:36px">{phone(A,"A · Red header","Red bar with white logo; white list below")}{phone(B,"B · White, red accents","Native iOS look; red only for logo, chips, active tab")}{phone(C,"C · Bold red","Red hero with dark-red card; list below")}</div>
<div style="display:flex;gap:40px;margin-top:34px;align-items:flex-end"><div><div style="font:600 15px system-ui;margin-bottom:10px">App icon</div><div style="display:flex;gap:20px">{icons}</div></div><div><div style="font:600 15px system-ui;margin-bottom:10px">Splash</div>{splash}</div></div>
</body></html>'''
open("options.html","w").write(html)

def optA(logo_h, title_px, title_pad):
    return f'<div style="background:{RED};padding-bottom:14px">{status.replace("40px","44px")}<div style="padding:0 16px;display:flex;align-items:center;justify-content:space-between">{logo(logo_h,"#fff","#fff","#fff")}<div style="font:500 14px system-ui;color:#fff;opacity:.9">Dining</div></div><div style="font:600 {title_px}px {SERIF};color:#fff;padding:{title_pad}px 16px 0">Mon · Lunch</div></div>'+rows(RED)+tabbar(RED)
A2=optA(38,21,10)
page=f'''<html><body style="margin:0;background:#fff;font-family:system-ui;padding:28px 36px">
<div style="display:flex;gap:40px">{phone(A,"Before","Logo 26pt · title 28pt")}{phone(A2,"Revised A","Logo 38pt · title 21pt")}</div></body></html>'''
open("a-revised.html","w").write(page)

TABLER='<link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/@tabler/icons-webfont@3.19.0/dist/tabler-icons.min.css">'
TABS=[("Now","clock"),("Halls","tools-kitchen-2"),("Cafés","coffee"),("Search","search")]
def ic(name,size,color): return f'<i class="ti ti-{name}" style="font-size:{size}px;color:{color};line-height:1"></i>'
def tb_glass():
    s='<div style="position:absolute;bottom:22px;left:14px;right:14px;display:flex;gap:10px;align-items:center">'
    s+='<div style="flex:1;height:58px;border-radius:29px;background:rgba(255,255,255,.88);box-shadow:0 6px 22px rgba(0,0,0,.14),0 0 0 .5px rgba(0,0,0,.08);display:flex;align-items:center;justify-content:space-around;padding:0 6px">'
    for i,(t,n) in enumerate(TABS[:3]):
        if i==0: s+=f'<div style="background:#F9E3E8;border-radius:22px;padding:6px 16px;text-align:center">{ic(n,22,RED)}<div style="font:600 10px system-ui;color:{RED};margin-top:2px">{t}</div></div>'
        else: s+=f'<div style="text-align:center;padding:6px 10px">{ic(n,22,"#3a3a3c")}<div style="font:500 10px system-ui;color:#3a3a3c;margin-top:2px">{t}</div></div>'
    s+='</div>'
    s+=f'<div style="width:58px;height:58px;border-radius:29px;background:rgba(255,255,255,.88);box-shadow:0 6px 22px rgba(0,0,0,.14),0 0 0 .5px rgba(0,0,0,.08);display:flex;align-items:center;justify-content:center">{ic("search",22,"#3a3a3c")}</div></div>'
    return s
UNDER='<div style="width:18px;height:3px;border-radius:2px;background:#fff;margin:4px auto 0"></div>'
def tb_red():
    s=f'<div style="position:absolute;bottom:0;left:0;right:0;height:70px;background:{RED};display:flex;justify-content:space-around;padding-top:9px">'
    for i,(t,n) in enumerate(TABS):
        c="#fff" if i==0 else "rgba(255,255,255,.62)"
        s+=f'<div style="text-align:center;width:60px">{ic(n,23,c)}<div style="font:{600 if i==0 else 500} 10px system-ui;color:{c};margin-top:3px">{t}</div>{UNDER if i==0 else ""}</div>'
    return s+'</div>'
def tb_shield():
    s='<div style="position:absolute;bottom:0;left:0;right:0;height:72px;background:#fff;border-top:0.5px solid #ddd;display:flex;justify-content:space-around;padding-top:7px">'
    for i,(t,n) in enumerate(TABS):
        if i==0:
            s+=f'<div style="text-align:center;width:60px"><div style="width:38px;height:38px;border-radius:19px;background:{RED};margin:0 auto;display:flex;align-items:center;justify-content:center">{mono_shield(24,"#fff")}</div><div style="font:600 10px system-ui;color:{RED};margin-top:2px">{t}</div></div>'
        else:
            s+=f'<div style="text-align:center;width:60px;padding-top:7px">{ic(n,23,"#8a8a8e")}<div style="font:500 10px system-ui;color:#8a8a8e;margin-top:3px">{t}</div></div>'
    return s+'</div>'
def screenA(tb):
    return optA(38,21,10).replace(tabbar(RED),"")+tb
tpage=f'''<html><head>{TABLER}</head><body style="margin:0;background:#fff;font-family:system-ui;padding:28px 36px">
<div style="display:flex;gap:36px">{phone(screenA(tb_glass()),"1 · Floating glass","iOS 26 native tab bar, red tint")}{phone(screenA(tb_red()),"2 · Red bar","Bookends the red header")}{phone(screenA(tb_shield()),"3 · Shield tab","Selected tab in a red disc; Now = shield")}</div>
</body></html>'''
open("tabbars.html","w").write(tpage)
