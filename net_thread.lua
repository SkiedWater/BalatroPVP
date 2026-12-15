-- BalatroPvP network worker. Runs in a love.thread so the game loop never blocks.
-- Requests arrive as JSON strings on 'balatro_pvp_outbox': {id, method, url, body}
-- Responses go to 'balatro_pvp_inbox': {id, ok, status, body, error}
local json_src = ...
require('love.timer')
local json = assert(loadstring(json_src, '=pvp_json'))()

local outbox = love.thread.getChannel('balatro_pvp_outbox')
local inbox = love.thread.getChannel('balatro_pvp_inbox')

local function parse_url(url)
  local scheme, rest = url:match('^(https?)://(.+)$')
  if not scheme then return nil end
  local hostport, path = rest:match('^([^/]+)(.*)$')
  if not hostport then return nil end
  local host, port = hostport:match('^(.-):(%d+)$')
  host = host or hostport
  port = tonumber(port) or (scheme == 'https' and 443 or 80)
  if path == '' then path = '/' end
  return scheme, host, port, path
end

---------------------------------------------------------------- WinHTTP (https)
local winhttp, ffi, kernel32
local function init_winhttp()
  if winhttp ~= nil then return winhttp end
  winhttp = false
  local ok = pcall(function()
    ffi = require('ffi')
    if ffi.os ~= 'Windows' then error('not windows') end
    ffi.cdef [[
      typedef void* HINTERNET;
      typedef unsigned long DWORD;
      typedef int BOOL;
      HINTERNET WinHttpOpen(const uint16_t*, DWORD, const uint16_t*, const uint16_t*, DWORD);
      HINTERNET WinHttpConnect(HINTERNET, const uint16_t*, unsigned short, DWORD);
      HINTERNET WinHttpOpenRequest(HINTERNET, const uint16_t*, const uint16_t*, const uint16_t*, const uint16_t*, const uint16_t**, DWORD);
      BOOL WinHttpSetTimeouts(HINTERNET, int, int, int, int);
      BOOL WinHttpSendRequest(HINTERNET, const uint16_t*, DWORD, const void*, DWORD, DWORD, uintptr_t);
      BOOL WinHttpReceiveResponse(HINTERNET, void*);
      BOOL WinHttpQueryHeaders(HINTERNET, DWORD, const uint16_t*, void*, DWORD*, DWORD*);
      BOOL WinHttpQueryDataAvailable(HINTERNET, DWORD*);
      BOOL WinHttpReadData(HINTERNET, void*, DWORD, DWORD*);
      BOOL WinHttpCloseHandle(HINTERNET);
      int MultiByteToWideChar(unsigned int, DWORD, const char*, int, uint16_t*, int);
      DWORD GetLastError(void);
    ]]
    kernel32 = ffi.C
    winhttp = ffi.load('winhttp')
  end)
  if not ok then winhttp = false end
  return winhttp
end

local function wide(s)
  local n = kernel32.MultiByteToWideChar(65001, 0, s, -1, nil, 0)
  local buf = ffi.new('uint16_t[?]', n)
  kernel32.MultiByteToWideChar(65001, 0, s, -1, buf, n)
  return buf
end

local session
local function https_request(method, host, port, path, body)
  local W = init_winhttp()
  if not W then return nil, nil, 'winhttp unavailable' end
  if not session then
    -- 4 = WINHTTP_ACCESS_TYPE_AUTOMATIC_PROXY (Win 8.1+), 0 = DEFAULT_PROXY fallback
    session = W.WinHttpOpen(wide('BalatroPvP/1.0'), 4, nil, nil, 0)
    if session == nil then session = W.WinHttpOpen(wide('BalatroPvP/1.0'), 0, nil, nil, 0) end
    if session == nil then session = nil; return nil, nil, 'WinHttpOpen failed' end
    W.WinHttpSetTimeouts(session, 10000, 10000, 15000, 15000)
  end
  local conn = W.WinHttpConnect(session, wide(host), port, 0)
  if conn == nil then return nil, nil, 'WinHttpConnect failed ' .. tonumber(kernel32.GetLastError()) end
  local req = W.WinHttpOpenRequest(conn, wide(method), wide(path), nil, nil, nil, 0x00800000) -- WINHTTP_FLAG_SECURE
  if req == nil then W.WinHttpCloseHandle(conn); return nil, nil, 'WinHttpOpenRequest failed' end
  local result_body, status, err
  local headers = wide('Content-Type: application/json\r\nAccept: application/json\r\n')
  local blen = body and #body or 0
  local bbuf = nil
  if blen > 0 then bbuf = ffi.new('char[?]', blen); ffi.copy(bbuf, body, blen) end
  if W.WinHttpSendRequest(req, headers, 0xFFFFFFFF, bbuf, blen, blen, 0) == 0 then
    err = 'send failed ' .. tonumber(kernel32.GetLastError())
  elseif W.WinHttpReceiveResponse(req, nil) == 0 then
    err = 'receive failed ' .. tonumber(kernel32.GetLastError())
  else
    local code = ffi.new('DWORD[1]')
    local size = ffi.new('DWORD[1]', 4)
    -- 19 = WINHTTP_QUERY_STATUS_CODE, 0x20000000 = WINHTTP_QUERY_FLAG_NUMBER
    if W.WinHttpQueryHeaders(req, 0x20000013, nil, code, size, nil) ~= 0 then status = tonumber(code[0]) end
    local parts, avail, got = {}, ffi.new('DWORD[1]'), ffi.new('DWORD[1]')
    while true do
      if W.WinHttpQueryDataAvailable(req, avail) == 0 then err = 'read failed'; break end
      local n = tonumber(avail[0])
      if n == 0 then break end
      local buf = ffi.new('char[?]', n)
      if W.WinHttpReadData(req, buf, n, got) == 0 then err = 'read failed'; break end
      parts[#parts + 1] = ffi.string(buf, tonumber(got[0]))
    end
    result_body = table.concat(parts)
  end
  W.WinHttpCloseHandle(req)
  W.WinHttpCloseHandle(conn)
  return result_body, status, err
end

---------------------------------------------------------------- socket.http (http)
local function http_request(method, url, body)
  local http = require('socket.http')
  local ltn12 = require('ltn12')
  http.TIMEOUT = 10
  local chunks = {}
  local _, status = http.request {
    url = url,
    method = method,
    headers = { ['Content-Type'] = 'application/json', ['Accept'] = 'application/json', ['Content-Length'] = tostring(body and #body or 0) },
    source = body and ltn12.source.string(body) or nil,
    sink = ltn12.sink.table(chunks),
  }
  if type(status) ~= 'number' then return nil, nil, tostring(status) end
  return table.concat(chunks), status, nil
end

---------------------------------------------------------------- curl (https on macOS/Linux, which ship curl)
local function sh_quote(s) return "'" .. tostring(s):gsub("'", "'\\''") .. "'" end

local function curl_command(method, url, body_file)
  return table.concat({ 'curl -sS -m 15 -X', method:upper():gsub('[^A-Z]', ''),
    "-H 'Content-Type: application/json' -H 'Accept: application/json'",
    body_file and ('--data-binary @' .. sh_quote(body_file)) or '',
    "-w '\\n%{http_code}'", sh_quote(url), '2>/dev/null' }, ' ')
end

local function curl_request(method, url, body)
  local body_file
  if body then
    body_file = os.tmpname()
    local f = assert(io.open(body_file, 'wb')); f:write(body); f:close()
  end
  local p = io.popen(curl_command(method, url, body_file))
  local out = p and p:read('*a') or ''
  if p then p:close() end
  if body_file then os.remove(body_file) end
  local resp, code = out:match('^(.-)\n?(%d%d%d)%s*$')
  code = tonumber(code)
  if not code or code == 0 then return nil, nil, 'curl request failed' end
  return resp, code, nil
end

---------------------------------------------------------------- main loop
while true do
  local raw = outbox:demand()
  if raw == 'QUIT' then break end
  local resp = { ok = false }
  local ok, perr = pcall(function()
    local msg = json.decode(raw)
    resp.id = msg.id
    local scheme, host, port, path = parse_url(msg.url)
    if not scheme then resp.error = 'bad url'; return end
    local body, status, err
    if scheme == 'https' then
      if init_winhttp() then
        body, status, err = https_request(msg.method, host, port, path, msg.body)
      else
        body, status, err = curl_request(msg.method, msg.url, msg.body)
      end
    else
      body, status, err = http_request(msg.method, msg.url, msg.body)
    end
    resp.status, resp.body, resp.error = status, body, err
    resp.ok = (err == nil and status ~= nil and status >= 200 and status < 300)
  end)
  if not ok then resp.error = tostring(perr) end
  inbox:push(json.encode(resp))
end
