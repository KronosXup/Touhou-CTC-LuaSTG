-- The low nine bits are shared by the 2.01 virtual keys and CTCRPY1.
-- Higher input bits are local shortcuts. Replay bit 512 means slow
-- movement at the end of a tick, independent of the pause binding.
local K = {
    LEFT = 1,
    RIGHT = 2,
    UP = 4,
    DOWN = 8,
    SLOW = 16,
    SHOT = 32,
    BOMB = 64,
    USER = 128,
    SKIP = 256,
    PAUSE = 512,
    RETRY = 1024,
    QUIT = 2048,
    WINDOW = 4096,
    FULLSCREEN = 8192,
}
K.PREVIOUS = K.LEFT + K.UP
K.NEXT = K.RIGHT + K.DOWN
K.VERTICAL = K.UP + K.DOWN
K.DIRECTIONS = K.LEFT + K.RIGHT + K.VERTICAL
K.MOVEMENT = K.DIRECTIONS + K.SLOW
K.BOMB_OR_USER = K.BOMB + K.USER
K.ACTIONS = K.SHOT + K.BOMB_OR_USER
K.GAMEPLAY = K.MOVEMENT + K.ACTIONS + K.SKIP

-- Some menus handle Q separately from X and pause.
K.CONFIRM, K.CANCEL = K.SHOT, K.BOMB
K.BACK = K.CANCEL + K.PAUSE
K.BACK_OR_QUIT = K.BACK + K.QUIT
K.PAUSE_OR_QUIT = K.PAUSE + K.QUIT
K.TRANSITION = K.DIRECTIONS + K.ACTIONS + K.PAUSE_OR_QUIT + K.RETRY

local band = bit.band
function K.held(keys, mask) return band(keys, mask) ~= 0 end

-- TH14/15 choose diagonals first. With no horizontal key Down wins Up+Down.
function K.flight(keys)
    local dx=band(keys,K.LEFT)~=0 and -1 or band(keys,K.RIGHT)~=0 and 1 or 0
    local up,down=band(keys,K.UP)~=0,band(keys,K.DOWN)~=0
    local dy=up and (dx~=0 or not down) and -1 or down and 1 or 0
    return dx,dy
end

function K.axes(keys)
    local dx = band(keys, K.RIGHT) / K.RIGHT - band(keys, K.LEFT) / K.LEFT
    local dy = band(keys, K.DOWN) / K.DOWN - band(keys, K.UP) / K.UP
    return dx, dy
end

-- Selection lists give the previous row priority when both keys are down.
function K.direction(keys, previous, following)
    if K.held(keys, previous) then return -1 end
    if K.held(keys, following) then return 1 end
    return 0
end

return K
