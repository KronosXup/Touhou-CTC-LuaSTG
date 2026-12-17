"""Make the 2.01 C attack use the dedicated orb path in combat.lua."""

from pathlib import Path


def patch(directory: Path) -> None:
    (target,) = [
        p
        for p in directory.glob("u*.lua")
        if p.read_bytes()[:128].lower().startswith(b"-- player/thc_marisa/include/player.dnh ")
    ]
    script = target.read_text(encoding="utf-8")
    # Mark both the travelling orb and its fragments. Ordinary shots must
    # never take the special clipping and penetration path.
    edits = [
        ("local _obj=e:Obj_Create(e.OBJ_SHOT)", "local _obj=e:Obj_Create(e.OBJ_SHOT,'orb')", 2),
        ("local _nX=e:GetPlayerX()", "local _nX=e.orbX or e:GetPlayerX()", 1),
        ("local _nY=e:GetPlayerY()", "local _nY=e.orbY or e:GetPlayerY()", 1),
        (
            "  for _j=0,math.ceil(4)-1 do\n   e:ObjEffect_SetVertexColor(_obj,_j,_nAlpha,255,192,255)",
            "  -- The 2.01 afterimage dims its tint as well as its opacity.\n"
            "  for _j=0,math.ceil(4)-1 do\n"
            "   e:ObjEffect_SetVertexColor(_obj,_j,_nAlpha,_nAlpha,(_nAlpha * 192 / 255),_nAlpha)",
            1,
        ),
    ]
    for before, after, count in edits:
        if script.count(before) != count:
            raise ValueError(f"Unexpected orb code in {target.name}: {before}")
        script = script.replace(before, after)
    target.write_text(script, encoding="utf-8", newline="\n")
