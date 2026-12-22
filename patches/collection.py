"""Keep the CTC item script intact apart from its homing decision."""

from pathlib import Path


def patch(out):
    targets = [
        p
        for p in Path(out).glob("u*.lua")
        if p.read_bytes()[:96].lower().startswith(b"-- script/thc/include/stage/item.dnh ")
    ]
    if len(targets) != 1:
        raise RuntimeError("item script not found")
    p = targets[0]
    text = p.read_text(encoding="utf-8")
    if "local function canPull(" in text:
        return
    hook = """-- The 384x448 field starts at (32,16). Keep the script's original
-- line at screen Y=128. Homing for Hakurei tokens and stars stays scripted.
local function canPull(e,kind,x,y)
 if kind==e.ITEMEX_HAKUREI or kind==e.ITEMEX_SCORE_STAR then return false end
 local p=e.w.p
 if p.lives<=0 or p.death>0 or p.respawn>0 or e.w.freezePlayer then return false end
 if p.y<128 then return true end
 local dx,dy=p.x-x,p.y-y
 local r=p.slow and 48 or 22
 return dx*dx+dy*dy<r*r
end
"""
    changes = [
        ("local F={}", hook + "local F={}"),
        (" local _bHoming=false", " local _bHoming=false\n local pulled=false"),
        (
            "   local _nSpeed=(- 2.5)",
            "   if (not e.w.options.reference or e.w.options.enhancedPickup) and not pulled and canPull(e,_nKind,_nX,_nY)then pulled=true;_bHoming=true end\n   local _nSpeed=(- 2.5)",
        ),
        (
            "if B.truth((B.truth((_nObjCount > 20)) and B.truth(_bHoming))) then",
            "if pulled or (_nObjCount>20 and _bHoming) then",
        ),
    ]
    for a, b in changes:
        if text.count(a) != 1:
            raise RuntimeError("changed item script: " + a)
        text = text.replace(a, b, 1)
    p.write_text(text, encoding="utf-8", newline="\n")
