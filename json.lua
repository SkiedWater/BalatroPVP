-- Minimal pure-Lua JSON (encode/decode). JSON null decodes to nil.
-- Empty tables encode as [] (the mod never sends empty objects).
local json = {}

local escapes = { ['"'] = '\\"', ['\\'] = '\\\\', ['\b'] = '\\b', ['\f'] = '\\f', ['\n'] = '\\n', ['\r'] = '\\r', ['\t'] = '\\t' }

local function encode_string(s)
  return '"' .. s:gsub('[%c"\\]', function(c) return escapes[c] or string.format('\\u%04x', c:byte()) end) .. '"'
end

local function is_array(t)
  local n = 0
  for k in pairs(t) do
    if type(k) ~= 'number' or k <= 0 or k % 1 ~= 0 then return false end
    n = n + 1
  end
  for i = 1, n do if t[i] == nil then return false end end
  return true
end

local encode
encode = function(v)
  local tv = type(v)
  if tv == 'nil' then return 'null'
  elseif tv == 'boolean' then return tostring(v)
  elseif tv == 'number' then
    if v ~= v or v == math.huge or v == -math.huge then return '0' end
    if v % 1 == 0 and math.abs(v) < 1e15 then return string.format('%d', v) end
    return string.format('%.14g', v)
  elseif tv == 'string' then return encode_string(v)
  elseif tv == 'table' then
    local out = {}
    if is_array(v) then
      for i = 1, #v do out[i] = encode(v[i]) end
      return '[' .. table.concat(out, ',') .. ']'
    end
    for k, val in pairs(v) do
      if type(val) ~= 'function' then out[#out + 1] = encode_string(tostring(k)) .. ':' .. encode(val) end
    end
    return '{' .. table.concat(out, ',') .. '}'
  end
  return 'null'
end
json.encode = encode

local function decode_error(str, i, msg)
  error(string.format('json decode error at %d: %s', i, msg), 0)
end

local function skip_ws(str, i)
  local _, e = str:find('^[ \n\r\t]*', i)
  return e + 1
end

local function utf8_char(cp)
  if cp < 0x80 then return string.char(cp)
  elseif cp < 0x800 then return string.char(0xC0 + math.floor(cp / 0x40), 0x80 + cp % 0x40)
  elseif cp < 0x10000 then return string.char(0xE0 + math.floor(cp / 0x1000), 0x80 + math.floor(cp / 0x40) % 0x40, 0x80 + cp % 0x40)
  end
  return string.char(0xF0 + math.floor(cp / 0x40000), 0x80 + math.floor(cp / 0x1000) % 0x40, 0x80 + math.floor(cp / 0x40) % 0x40, 0x80 + cp % 0x40)
end

local decode_value

local function decode_string(str, i)
  local out, j = {}, i + 1
  while true do
    local c = str:sub(j, j)
    if c == '' then decode_error(str, j, 'unterminated string') end
    if c == '"' then return table.concat(out), j + 1 end
    if c == '\\' then
      local n = str:sub(j + 1, j + 1)
      local map = { b = '\b', f = '\f', n = '\n', r = '\r', t = '\t', ['"'] = '"', ['\\'] = '\\', ['/'] = '/' }
      if map[n] then out[#out + 1] = map[n]; j = j + 2
      elseif n == 'u' then
        local cp = tonumber(str:sub(j + 2, j + 5), 16) or decode_error(str, j, 'bad \\u')
        j = j + 6
        if cp >= 0xD800 and cp <= 0xDBFF and str:sub(j, j + 1) == '\\u' then
          local lo = tonumber(str:sub(j + 2, j + 5), 16)
          if lo and lo >= 0xDC00 and lo <= 0xDFFF then
            cp = 0x10000 + (cp - 0xD800) * 0x400 + (lo - 0xDC00); j = j + 6
          end
        end
        out[#out + 1] = utf8_char(cp)
      else decode_error(str, j, 'bad escape') end
    else
      local s, e = str:find('^[^"\\]+', j)
      out[#out + 1] = str:sub(s, e); j = e + 1
    end
  end
end

decode_value = function(str, i)
  i = skip_ws(str, i)
  local c = str:sub(i, i)
  if c == '{' then
    local obj = {}
    i = skip_ws(str, i + 1)
    if str:sub(i, i) == '}' then return obj, i + 1 end
    while true do
      if str:sub(i, i) ~= '"' then decode_error(str, i, 'expected key') end
      local k; k, i = decode_string(str, i)
      i = skip_ws(str, i)
      if str:sub(i, i) ~= ':' then decode_error(str, i, 'expected :') end
      local v; v, i = decode_value(str, i + 1)
      obj[k] = v
      i = skip_ws(str, i)
      local d = str:sub(i, i)
      if d == '}' then return obj, i + 1 end
      if d ~= ',' then decode_error(str, i, 'expected , or }') end
      i = skip_ws(str, i + 1)
    end
  elseif c == '[' then
    local arr, n = {}, 0
    i = skip_ws(str, i + 1)
    if str:sub(i, i) == ']' then return arr, i + 1 end
    while true do
      local v; v, i = decode_value(str, i)
      n = n + 1; arr[n] = v
      i = skip_ws(str, i)
      local d = str:sub(i, i)
      if d == ']' then return arr, i + 1 end
      if d ~= ',' then decode_error(str, i, 'expected , or ]') end
      i = i + 1
    end
  elseif c == '"' then return decode_string(str, i)
  elseif str:sub(i, i + 3) == 'true' then return true, i + 4
  elseif str:sub(i, i + 4) == 'false' then return false, i + 5
  elseif str:sub(i, i + 3) == 'null' then return nil, i + 4
  else
    local s, e = str:find('^-?%d+%.?%d*[eE]?[-+]?%d*', i)
    if not s then decode_error(str, i, 'unexpected character') end
    return tonumber(str:sub(s, e)), e + 1
  end
end

function json.decode(str)
  if type(str) ~= 'string' then return nil end
  local v = decode_value(str, 1)
  return v
end

return json
