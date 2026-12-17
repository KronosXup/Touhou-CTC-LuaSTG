-- CTCRPY1 and the profile store the same eight printable ASCII bytes.
local grid = {
    'ABCDEFGHIJKLM',
    'NOPQRSTUVWXYZ',
    'abcdefghijklm',
    'nopqrstuvwxyz',
    '0123456789+-=',
    '.,!?@:;[]()_/',
    '{}|~^#$%&* ',
}
local N = { limit = 8, columns = #grid[1], rows = #grid }

function N.valid(name) return type(name) == 'string' and #name <= N.limit and not name:find('[^ -~]') end

function N.key(x, y)
    if y == N.rows then
        if x == N.columns then return 'finish' end
        if x == N.columns - 1 then return 'backspace' end
    end
    return grid[y]:sub(x, x)
end

return N
