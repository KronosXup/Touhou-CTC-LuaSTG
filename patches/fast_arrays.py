"""Keep value-copy semantics for shared script arrays. Only these private tables may mutate."""

from pathlib import Path


def change(source, before, after):
    if source.count(before) != 1:
        raise ValueError("Unexpected generated code near " + before[:80])
    return source.replace(before, after)


def arrays(s):
    return change(s, "_array=cat(_array,{_nExpr})", "_array[_i+1]=_nExpr")


def common(s):
    return change(
        s,
        """ for _i=0,math.ceil(e.FLAN_RANDTABLE_LENGTH)-1 do
  e.m_anFlanRandomTable=cat(e.m_anFlanRandomTable,{e:rand_int(e.FLAN_RANDTABLE_NUM_MIN,e.FLAN_RANDTABLE_NUM_MAX)})""",
        """ -- Private per actor. Preserve all 255 draws, including repeated initialization.
 local randomTable=e.m_anFlanRandomTable
 for _i=0,math.ceil(e.FLAN_RANDTABLE_LENGTH)-1 do
  randomTable[#randomTable+1]=e:rand_int(e.FLAN_RANDTABLE_NUM_MIN,e.FLAN_RANDTABLE_NUM_MAX)""",
    )


def queue(s):
    return change(
        s,
        " e:SetCommonDataEx(e.CL_CDNS_TEMP,e.CL_CD_ITEM_QUEUE_CREATE,cat(_aItem,{_aItemInfo}))",
        """ _aItem[#_aItem+1]=_aItemInfo
 e:SetCommonDataEx(e.CL_CDNS_TEMP,e.CL_CD_ITEM_QUEUE_CREATE,_aItem)""",
    )


def background(s):
    head = "e.m_anStage3DEffect"
    s = change(
        s,
        " " + head + "X=cat",
        """ -- These columns are private to the background. Append one row to
 -- every column without copying the previous particles.
 local j=#e.m_anStage3DEffectLifeTime+1
 e.m_anStage3DEffectX=cat""",
    )
    s = change(
        s,
        """   for _i=math.ceil(e:length(e.m_anStage3DEffectLifeTime))-1,0,-1 do
    e.m_anStage3DEffectLifeTime=put(e.m_anStage3DEffectLifeTime,B.sub(at(e.m_anStage3DEffectLifeTime,_i),1),_i)
    if B.truth((at(e.m_anStage3DEffectLifeTime,_i) <= 0)) then""",
        """   -- Remove expired rows backwards, retaining draw order. Keep every
   -- per-axis single-precision addition and the original lifetime tick.
   local life=e.m_anStage3DEffectLifeTime
   for j=#life,1,-1 do
    life[j]=B.sub(life[j],1)
    if life[j]<=0 then""",
    )
    columns = {"LifeTime": "_nLifeTime", "StartTime": "e.m_nFlanCount"}
    for prefix in ("", "Rotate"):
        for axis in "XYZ":
            name, speed = prefix + axis, prefix + "Speed" + axis
            columns[name], columns[speed] = "_n" + prefix + "Start" + axis, "_n" + speed
            x, v = head + name, head + speed
            s = change(
                s, f"{x}=put({x},B.add(at({x},_i),at({v},_i)),_i)", f"{x}[j]=B.add({x}[j],{v}[j])"
            )
    for name, value in columns.items():
        x = head + name
        s = change(s, f"{x}=cat({x},{{{value}}})", f"{x}[j]={value}")
        s = change(s, f"{x}=e:erase({x},_i)", f"table.remove({x},j)")
    return s


def patch(directory):
    scripts = {
        "lib/flan/lib/common/array.dnh": arrays,
        "lib/flan/lib/common_without_event/common.dnh": common,
        "lib/thccl/common.dnh": queue,
        "script/thc/include/stage/misc.dnh": background,
    }
    edits = {}
    for path in Path(directory).glob("u*.lua"):
        with path.open(encoding="utf-8") as stream:
            header = stream.readline().strip().lower()
        name = header.removeprefix("-- ").removesuffix(" include")
        if name in scripts:
            edits[path] = scripts.pop(name)(path.read_text(encoding="utf-8"))
    if scripts:
        raise ValueError("Missing scripts: " + ", ".join(scripts))
    for path, source in edits.items():
        path.write_text(source, encoding="utf-8", newline="\n")
