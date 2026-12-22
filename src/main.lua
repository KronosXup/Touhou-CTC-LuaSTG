-- 東方夢終劇 2.01 / LuaSTG Evo
package.path='src/?.lua;'..package.path
local L=lstg
local Session=require('session')
local R=require('gfx')
local S=require('screen')
local D=require('display')
local Input=require('input')
local Key=require('keys')
local T=require('timing')
local audio=require('audio')
local u,mode,displayPath,previous
local driver
local ready=false
local windowMode=2
local win=jit and jit.os=='Windows'
local software=win and os.getenv('CTC_SOFTWARE')=='1'
local menuPresented=false
local titleTrace=0
local retryDown=false
local traceTick
-- Only game ticks and fractional ship motion can change a normal
-- playfield between input samples. Never reuse a menu, transient input
-- preview, blur surface, replay overlay or a frame across context changes.
local cacheScene=os.getenv('CTC_CACHE')~='0'
local painted,stamp,px,py,slow,settled
local function unchanged()
    local w=u.world
    if not cacheScene or u.scene~='play' or u.playback or not w or not w.renderFrame
        or not w.status or not w.stage.m_bResume or w.feedback or w.dialog
        or w.blur or w.bomb or w.freezePlayer or w.ended then
        painted=nil
        return false
    end
    local p=w.p
    -- The first pass can prepare score popups, spell names
    -- or stage results for the next draw. Let that draw happen even
    -- if the ship is still. Subsequent samples can use the same image.
    local sameTick=painted==w and stamp==w.tick
    if sameTick and settled and px==p.x and py==p.y and slow==p.slow then return true end
    settled=sameTick
    painted,stamp,px,py,slow=w,w.tick,p.x,p.y,p.slow
    return false
end
local function display(newMode)
    painted=nil
    mode=D.apply(newMode,R)
    Input.focus()
    if mode<5 then windowMode=mode end
    if not driver and not software then D.save(displayPath,mode)end
    T.reset()
end
function GameInit()
    require('savefile').prepare()
    local zh=require('language').zh
    L.SetTitle((zh and '东方梦终剧' or '東方夢終劇')..' ～ Concealed the Conclusion  [F9]'..(software and ' (CPU)' or ''))
    print('CTC build F9-20261222-W1012D')
    require('packcheck')(L)
    displayPath='save/display.dat'
    previous=0
    local opts={path='save/records.dat',audio=audio,graphics=R,seed=os.time()%4294967296,
        opened=os.getenv('CTC_ORIGINAL_LOCKS')~='1'}
    opts.reference,opts.direct=true,true
    opts.wholeStep=true
    opts.enhancedPickup=true
    opts.shortVolley=true
    opts.clearPlus,opts.cutMissLaser,opts.fixReentry=true,true,true
    if os.getenv('CTC_TEST_FRAMES')and os.getenv('CTC_TEST_DIR')then
        driver=require('tests.native')
        driver.options(opts)
        display(tonumber(os.getenv('CTC_TEST_MODE'))or 0)
    else
        display(software and 0 or D.load(displayPath))
    end
    -- Configure the final window before creating any framebuffer, shader
    -- or synchronization object belonging to its OpenGL context.
    R.init()
    T.init()
    audio.init()
    if win then print('CTC video',software and 'software' or 'default',mode)end
    u=Session.new(opts)
    ready=true
end
function GameExit()
    T.reset()
    if ready then u:close()end
    audio.close()
end
function FocusGainFunc()
    painted=nil
    if ready then T.reset();Input.focus();Input.reset();u:reset();previous=0 end
end
function FocusLoseFunc()
    painted=nil
    if ready and not driver then
        u:pause();u:reset();Input.reset();T.reset();previous=0
        if not u.exitChoice then u:save()end
    end
end
function FrameFunc()
    if driver then return driver.step(u)end
    local playing=u.scene=='play' and not u.playback
    local dt=T.step(playing,false)
    local keys=Input.sample(false,false,playing)
    if u.saveIssue=='write' and not u.playback then
        local k=L.Input.Keyboard
        local retry=k.F5 and (k.GetKeyState(k.F5) or L.GetLastKey and L.GetLastKey()==k.F5)
        if retry and not retryDown then
            u:retrySave();painted=nil
            if u.exit then return true end
        end
        retryDown=retry
    else retryDown=false end
    local pressed=bit.band(keys,bit.bnot(previous))
    previous=keys
    if Key.held(pressed,Key.WINDOW) then
        if Key.held(keys,Key.SLOW) then display(mode>=5 and mode<9 and mode+1 or 5)
        else display(D.nextWindow(mode))end
        return false
    end
    if Key.held(pressed,Key.FULLSCREEN) then
        display(mode>=5 and windowMode or (Key.held(keys,Key.SLOW) and 9 or 8))
        return false
    end
    if win and titleTrace==0 and u.scene=='title' and Key.held(pressed,Key.CONFIRM) then
        local s=u.world.stage
        print('CTC title confirm',u.world.tick,s:GetPhase(),s.m_nMenuCursorMain)
        titleTrace=1
    end
    u:advance(keys,dt)
    if titleTrace==1 and u.scene=='title' then
        local s=u.world.stage
        if s:GetPhase()~=s.MENU_PHASE_MAIN and not s.m_bMenuFirstFadeIn then
            print('CTC title change',u.world.tick,s:GetPhase())
            titleTrace=2
        end
    end
    audio.respond(u.world)
    if u.changed then u.changed=false;T.reset()end
    return u.exit or false
end
function RenderFunc()
    if unchanged()then
        R.presentAgain()
    else
        R.frame()
        S.draw(u)
        R.finish()
    end
    if win and not menuPresented and u.scene=='title' and u.world.tick>=180 then
        menuPresented=true
        print('CTC menu rendered',u.world.tick,u.world.stage:GetPhase())
    end
    if titleTrace==2 then
        print('CTC title displayed',u.world.tick)
        titleTrace=3;traceTick=u.clock
    elseif titleTrace==3 and u.clock-traceTick>=60 then
        print('CTC title active',u.scene,u.world.tick)
        titleTrace=4
    end
    if driver then driver.rendered(u)
    else T.rendered(u.scene=='play')end
end
