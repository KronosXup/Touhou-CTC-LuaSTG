"""F9 changes to the 2.01 scripts after translation. Replay switches live in Lua."""

from pathlib import Path


def amend(directory, script, changes, *, kind="include"):
    targets = []
    for path in directory.glob("u????.lua"):
        with path.open("rb") as source:
            if source.readline().strip() == f"-- {script} {kind}".encode():
                targets.append(path)
    if len(targets) != 1:
        raise ValueError(f"Expected one unit for {script}, got {len(targets)}")
    target = targets[0]
    text = target.read_text(encoding="utf-8")
    for before, after in changes:
        if text.count(before) != 1:
            raise ValueError(f"Translation changed in {script}: {before!r}")
        text = text.replace(before, after)
    target.write_text(text, encoding="utf-8", newline="\n")


def patch(directory: Path) -> None:
    shot = " for T17=1,math.ceil(e:truncate((e.FLAN_PLAYER_SHOT_FRAME / e.FLAN_PLAYER_SHOT_INTERVAL))) do"
    amend(
        directory,
        "lib/FLAN/LIB/PLAYER/PatternShot.dnh",
        [
            (
                shot,
                shot
                + """
  -- The second half of a volley is optional only in the short-tap trial.
  if T17==4 and e.w.options.shortVolley and not e.m_bFlanKeyShot then break end""",
            ),
        ],
    )

    fire = "  e:ShotLaser(_nParentBitDir,_nParentBitObj)"
    amend(
        directory,
        "player/THC_MARISA/4.dnh",
        [
            (
                fire,
                """  local w=e.w
  if w.options.cutMissLaser and (w.p.respawn>0 or w.p.lives<=0) then
   w.beamCutUsed=true
   return
  end
"""
                + fire,
            ),
        ],
        kind="script_player_main",
    )

    gauge = "   e.m_nInYanGauge=B.add(e.m_nInYanGauge,((B.sub(_nHakurei,_nHakureiPrev) * "
    factor = "at({1,(_nStage / 6)},(_nStage <= 6))"
    wave = "  e.m_nInYanShockRadius=e:ceil(e:Smooth("
    timeout = """  e.FLAN_PLAYER_COLLISION_HIT=0
  e:DeleteEnemyShotImmediatelyInCircle(e.SHOT,e:GetPlayerX(),e:GetPlayerY(),6)"""
    amend(
        directory,
        "player/THC_MARISA/INCLUDE/Player.dnh",
        [
            (
                gauge + factor,
                f"   local factor={factor}\n"
                "   if e.w.jp201 then factor=B.single(factor) end\n" + gauge + "factor",
            ),
            (
                wave,
                """  if e.w.options.clearPlus then
   e.w:orbStep(_nX,_nY,_i,_nLifeTime,_nRadius,_nSpeed,_nNum,e.PLAYER_INYAN_SHOT2HAKUREI_INTERVAL)
  end
"""
                + wave,
            ),
            (
                timeout,
                """  if e.w.fsdStarting and e.w.jp201 and not e.w.options.legacyFSD then
   e.w.fsdStartupHandled=true
  else
   e.FLAN_PLAYER_COLLISION_HIT=0
   e:DeleteEnemyShotImmediatelyInCircle(e.SHOT,e:GetPlayerX(),e:GetPlayerY(),6)
  end""",
            ),
        ],
    )

    start = " local _nTime=(- 1)\n while B.truth((_nTime == (- 1))) do"
    rate = " local _nRate=at({29,18,11,9},"
    timer = "  e:SetCommonDataEx(e.CL_CDNS_TEMP,e.CL_CD_BOSS_FSD_TIME,_nTime)"
    amend(
        directory,
        "script/thC/STAGE/6.dnh",
        [
            (
                start,
                """ -- ReimuW0 writes zero to start the duel. Only later zeroes mean timeout.
 e.w.fsdStarting=true
"""
                + start,
            ),
            (rate, " e.w.fsdStarting=nil\n" + rate),
            (
                timer,
                timer
                + """
  -- PlayerFirst registered this tick's hit circle before the timer reached zero.
  if _nTime==0 and e.w.jp201 and not e.w.options.legacyFSD then
   e.w.fsdStartupHandled=true
   local p=e.w.p
   p.hit=0
   e.w.player.FLAN_PLAYER_COLLISION_HIT=0
   e.w.player:DeleteEnemyShotImmediatelyInCircle(e.SHOT,p.x,p.y,6)
  end""",
            ),
        ],
    )

    boss = "\n e:CreateEnemyBossFromFile(at(e.SPELL_PRACTICE_LOAD_LIST_ENEMY,0)"
    amend(
        directory,
        "script/thC/STAGE/SpellPractice.dnh",
        [
            (
                " e:__Wait(100)" + boss,
                """ -- PlaySpell in SCC yields twice before creating the boss. The regular
 -- practice countdown belongs to the base game only.
 e:__Wait(e.w.jp201 and e.w.sccID and 2 or 100)"""
                + boss,
            ),
        ],
    )
