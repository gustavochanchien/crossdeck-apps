return function(env)
  local K, R = env.kit, {}
  local U1 = 'https://api.todoist.com/api/v1'
  local U2 = 'https://tasks.googleapis.com/tasks/v1'
  local U3 = 'https://oauth2.googleapis.com/token'
  local U4 = 'https://api.ticktick.com/open/v1'
  local U5 = 'https://ticktick.com/oauth/token'
  local NM = { todoist = 'Todoist', google = 'Google', ticktick = 'TickTick' }
  local FL = { 'id', 'src', 'label', 'token', 'g_id', 'g_secret', 'g_refresh', 'g_access', 'g_exp', 'tt_id', 'tt_secret', 'tt_code', 'tt_refresh' }
  local MO = { 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec' }
  local WD = { 'Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat' }
  local EV = { { 15, 'Every 15 min' }, { 30, 'Every 30 min' }, { 60, 'Every hour' }, { 180, 'Every 3 hours' }, { 360, 'Every 6 hours' }, { 0, 'Never' } }
  local TU = { DAILY = 'day', WEEKLY = 'week', MONTHLY = 'month', YEARLY = 'year' }

  local A, L, P, E, Q, F, G = {}, {}, {}, {}, {}, {}, {}
  local B, S, T, C, X, Y = false, nil, false, nil, nil, nil

  local function je(v) local j = ctx.json; if not j then return nil end; local o, s = pcall(j.encode, j, v); return o and s or nil end
  local function jd(s) local j = ctx.json; if not j or type(s) ~= 'string' or s == '' then return nil end; local o, v = pcall(j.decode, j, s); return o and v or nil end
  local function st(v) return type(v) == 'string' and v or (type(v) == 'number' and tostring(math.tointeger(v) or v)) or nil end
  local function ue(s) return ctx.url and ctx.url:encode(tostring(s)) or tostring(s) end
  local function ns() local k = ctx.clock; local o, t = k and pcall(k.now, k) or false, nil; return (o and type(t) == 'table' and tonumber(t.epoch_sec)) and math.floor(tonumber(t.epoch_sec)) or 0, t end
  local function ga(i) for _, a in ipairs(A) do if a.id == i then return a end end end
  local function ry(a)
    if a.src == 'todoist' then return (a.token or '') ~= '' end
    if a.src == 'ticktick' then return (a.token or '') ~= '' or ((a.tt_code or '') ~= '' and (a.tt_id or '') ~= '') end
    return (a.g_refresh or '') ~= '' and (a.g_id or '') ~= ''
  end
  function R.label(x) local a = ga(type(x) == 'table' and (x.acc or x.id) or x); return a and (NM[a.src] .. (a.label and (' (' .. a.label .. ')') or '')) or (NM[type(x) == 'table' and x.src or ''] or '?') end
  function R.configured(s) for _, a in ipairs(A) do if ry(a) and (not s or a.src == s) then return true end end; return false end
  function R.accounts() return A end
  function R.ready(a) return ry(a) end
  function R.lists() return L end
  function R.status() return S end
  function R.error(i) return E[i] end
  function R.busy() return B end
  function R.waiting() return #P end

  local function sa()
    local o = {}; for _, a in ipairs(A) do local t = {}; for _, f in ipairs(FL) do if a[f] then t[f] = tostring(a[f]) end end; o[#o + 1] = t end
    K.write('remote_accounts.json', je(o) or '[]')
  end
  local function sl()
    local s = je(L) or '[]'
    if #s > 262144 then
      local m = {}
      for i, l in ipairs(L) do m[i] = not l.filter and l or { acc = l.acc, src = l.src, rid = l.rid, name = l.name, filter = true, query = l.query, lang = l.lang, err = l.err, items = {} } end
      s = je(m) or '[]'
    end
    K.write('remote.json', s); K.write('remote_pending.json', #P > 0 and (je(P) or '[]') or '[]')
  end

  function R.load()
    A, L, P = {}, {}, {}
    local d = jd(K.read('remote_accounts.json'))
    for _, x in ipairs(type(d) == 'table' and d or {}) do
      if type(x) == 'table' and st(x.id) and NM[x.src] then local a = {}; for _, f in ipairs(FL) do a[f] = st(x[f]) end; A[#A + 1] = a end
    end
    d = jd(K.read('remote.json'))
    for _, x in ipairs(type(d) == 'table' and d or {}) do
      if type(x) == 'table' and x.src and x.name and ga(st(x.acc)) then
        local t = {}
        for _, v in ipairs(type(x.items) == 'table' and x.items or {}) do
          if type(v) == 'table' and type(v.text) == 'string' then
            t[#t + 1] = { text = v.text, done = v.done == true, rid = st(v.rid), depth = tonumber(v.depth) or 0, due = st(v.due), rec = st(v.rec), proj = st(v.proj) }
          end
        end
        L[#L + 1] = { acc = st(x.acc), src = x.src, rid = st(x.rid), name = x.name, items = t, filter = x.filter == true or nil, query = st(x.query), lang = st(x.lang), err = st(x.err) }
      end
    end
    d = jd(K.read('remote_pending.json'))
    for _, v in ipairs(type(d) == 'table' and d or {}) do if type(v) == 'table' and v.op and ga(st(v.acc)) then P[#P + 1] = v end end
  end

  local function put_a(s, l, f)
    local i = s .. (l and ('-' .. l) or ''); local a = ga(i)
    if not a then a = { id = i, src = s, label = l }; A[#A + 1] = a end
    for k, v in pairs(f) do a[k] = v end; E[i] = nil; return a
  end
  function R.set_todoist(t) put_a('todoist', nil, { token = t }); sa() end
  function R.remove(i)
    local a, l, p = {}, {}, {}
    for _, v in ipairs(A) do if v.id ~= i then a[#a + 1] = v end end
    for _, v in ipairs(L) do if v.acc ~= i then l[#l + 1] = v end end
    for _, v in ipairs(P) do if v.acc ~= i then p[#p + 1] = v end end
    A, L, P, E[i] = a, l, p, nil; sa(); sl(); env.changed()
  end

  function R.import_files()
    local f = ctx.files; if not f then return nil end
    local h = {}; local o, d = pcall(f.list, f)
    if o and type(d) == 'table' then for _, v in ipairs(d) do local n = type(v) == 'table' and v.name or (type(v) == 'string' and v or nil); if type(n) == 'string' then h[#h + 1] = n end end end
    if #h == 0 then h = { 'todoist.txt', 'google.txt' } end
    local r = {}
    for _, n in ipairs(h) do
      local b, e = n:lower():match('^(%a+)(.-)%.txt$')
      local l = e and e ~= '' and e:match('^[%-_ ]+(.+)$') or nil
      local s = (b and NM[b] and (e == '' or (l and l:match('^[%w%-_ ]+$')))) and b or nil
      local x, y = s and pcall(f.exists, f, n) or false, false
      local u, z = (x and y) and pcall(f.read, f, n, 0, 8192) or false, nil
      if u and type(z) == 'string' then
        pcall(f.remove, f, n)
        local v = {}; for ln in (z .. '\n'):gmatch('([^\n]*)\n') do local k, w = ln:gsub('\r', ''):match('^%s*([%w_]+)%s*[=:]%s*(.-)%s*$'); if k then v[k:lower()] = w end end
        local lb = NM[s] .. (l and (' (' .. l .. ')') or '')
        if s == 'todoist' then
          local t = v.token or v.todoist or z:match('^%s*(%w+)%s*$')
          if t and t ~= '' then put_a(s, l, { token = t }); r[#r + 1] = lb .. ' set up' else r[#r + 1] = n .. ': no token' end
        elseif s == 'ticktick' then
          local t = v.access_token or v.token or z:match('^%s*([%w%-]+)%s*$')
          if t and t ~= '' and not v.code then put_a(s, l, { token = t, tt_id = v.client_id, tt_secret = v.client_secret, tt_refresh = v.refresh_token, tt_code = nil }); r[#r + 1] = lb .. ' set up'
          elseif v.client_id and v.client_secret and v.code then put_a(s, l, { token = nil, tt_id = v.client_id, tt_secret = v.client_secret, tt_code = v.code }); r[#r + 1] = lb .. ': signing in'
          else r[#r + 1] = n .. ' invalid' end
        elseif v.client_id and v.client_secret and v.refresh_token then
          put_a(s, l, { g_id = v.client_id, g_secret = v.client_secret, g_refresh = v.refresh_token, g_access = nil, g_exp = nil }); r[#r + 1] = lb .. ' set up'
        else r[#r + 1] = n .. ' invalid' end
      end
    end
    if #r == 0 then return nil end; sa(); return table.concat(r, '; ')
  end

  local function fin(m) B, Q, S = false, {}, m; sl(); env.changed(); K.refresh() end
  local function nx() local x = table.remove(Q, 1); if x then x.f(x[1], x[2], x[3], x[4], x[5]) end end
  local function qh(i, f, ...) table.insert(Q, 1, { i = i, f = f, ... }) end
  local function qt(i, f, ...) Q[#Q + 1] = { i = i, f = f, ... } end
  local function fl(a, m) E[a.id] = m; local k = {}; for _, x in ipairs(Q) do if x.i ~= a.id then k[#k + 1] = x end end; Q = k; nx() end
  local snd
  local function nr(_, r) local c = C; C = nil; local o, e = pcall(c, r); if not o then fin('Sync error: ' .. tostring(e)) elseif e ~= false then nx() end end
  local function rt() local x, y = X, Y; X, Y = nil, nil; if x then snd(x, y) end end
  function snd(p, c)
    C = c; local o, j, e = pcall(ctx.net.request, ctx.net, p, nr)
    if not o or not j then C = nil; if o and e == 'busy' then X, Y = p, c; pcall(ctx.after, ctx, 1500, rt); return end; fin('Sync error: ' .. tostring(o and e or j)) end
  end
  local function off(r)
    if r and r.ok then return false end
    local e = r and r.err or 'no answer'
    fin((e == 'no_network' and 'No Wi-Fi' or ('Network: ' .. tostring(e))) .. (#P > 0 and (', ' .. #P .. ' waiting') or ''))
    return true
  end
  local function hd(a, j)
    local h = { authorization = 'Bearer ' .. (a.src == 'google' and (a.g_access or '') or (a.token or '')) }
    if j then h['content-type'] = 'application/json' end; return h
  end

  local function tk(a, f, rf)
    if a.src == 'google' then
      local n = ns()
      if a.g_access and tonumber(a.g_exp) and n > 0 and n < tonumber(a.g_exp) - 60 then f(); return end
      snd({ url = U3, method = 'POST', headers = { ['content-type'] = 'application/x-www-form-urlencoded' },
            body = 'client_id=' .. ue(a.g_id or '') .. '&client_secret=' .. ue(a.g_secret or '') .. '&refresh_token=' .. ue(a.g_refresh or '') .. '&grant_type=refresh_token' }, function(r)
        if off(r) then return false end
        local d = jd(r.body)
        if r.status ~= 200 or type(d) ~= 'table' or type(d.access_token) ~= 'string' then fl(a, 'sign-in refused'); return false end
        a.g_access, a.g_exp = d.access_token, tostring((n > 0 and n or 0) + (tonumber(d.expires_in) or 3600)); sa(); f(); return false
      end)
    elseif a.src == 'ticktick' then
      local g
      if rf and (a.tt_refresh or '') ~= '' then g = 'grant_type=refresh_token&refresh_token=' .. ue(a.tt_refresh)
      elseif not rf and (a.token or '') == '' and (a.tt_code or '') ~= '' then g = 'grant_type=authorization_code&code=' .. ue(a.tt_code) .. '&redirect_uri=http%3A%2F%2Flocalhost'
      else if rf then fl(a, 'token not accepted') return end; f(); return end
      local b = ctx.base64 and ctx.base64:encode((a.tt_id or '') .. ':' .. (a.tt_secret or '')) or ''
      snd({ url = U5, method = 'POST', body = g .. '&scope=tasks%3Aread%20tasks%3Awrite',
            headers = { ['content-type'] = 'application/x-www-form-urlencoded', authorization = 'Basic ' .. b } }, function(r)
        if off(r) then return false end
        local d = jd(r.body); a.tt_code = nil
        if r.status ~= 200 or type(d) ~= 'table' or type(d.access_token) ~= 'string' then sa(); fl(a, 'sign-in refused'); return false end
        a.token = d.access_token; if st(d.refresh_token) then a.tt_refresh = st(d.refresh_token) end; sa(); f(); return false
      end)
    else f() end
  end

  local function fnd(i, l, t)
    for _, x in ipairs(L) do
      if x.acc == i and x.rid == l then
        if not t then return x end
        for _, v in ipairs(x.items) do if v.rid == t then return x, v end end; return x
      end
    end
  end
  local function mrk(i, s, l, t, d)
    for _, x in ipairs(L) do if x.acc == i and (x.rid == l or s == 'todoist') then for _, v in ipairs(x.items) do if v.rid == t then v.done = d end end end end
  end

  local function rop(a, o)
    local p
    if a.src == 'ticktick' then
      p = o.op == 'add' and { url = U4 .. '/task', method = 'POST', headers = hd(a, true), body = je({ title = o.text, projectId = o.list }) }
        or o.op == 'close' and { url = U4 .. '/project/' .. ue(o.list) .. '/task/' .. ue(o.item) .. '/complete', method = 'POST', headers = hd(a), body = '' }
        or { url = U4 .. '/task/' .. ue(o.item), method = 'POST', headers = hd(a, true), body = je({ id = o.item, projectId = o.list, status = 0 }) }
    elseif a.src == 'todoist' then
      p = o.op == 'add' and { url = U1 .. '/tasks', method = 'POST', headers = hd(a, true), body = je({ content = o.text, project_id = o.list }) }
        or { url = U1 .. '/tasks/' .. ue(o.item) .. '/' .. o.op, method = 'POST', headers = hd(a), body = '' }
    else
      local b = U2 .. '/lists/' .. ue(o.list) .. '/tasks'
      p = o.op == 'add' and { url = b, method = 'POST', headers = hd(a, true), body = je({ title = o.text }) }
        or { url = b .. '/' .. ue(o.item), method = 'PATCH', headers = hd(a, true), body = o.op == 'close' and '{"status":"completed"}' or '{"status":"needsAction","completed":null}' }
    end
    local function go()
      snd(p, function(r)
        if off(r) then return false end
        if r.status == 401 or r.status == 403 then
          if a.src == 'google' and not o.rt then o.rt, a.g_access = true, nil; qh(a.id, rop, a, o); return end
          if a.src == 'ticktick' and not o.rt and (a.tt_refresh or '') ~= '' then o.rt = true; qh(a.id, tk, a, go, true); return end
          fl(a, 'token not accepted'); return false
        end
        for i, v in ipairs(P) do if v == o then table.remove(P, i); break end end
        o.rt = nil; sl(); if r.status >= 400 and r.status ~= 429 then E[a.id] = 'HTTP ' .. r.status end
      end)
    end
    tk(a, go)
  end

  local function tr(w, dl)
    table.sort(w, function(x, y) if dl and x.done ~= y.done and not x.p and not y.p then return y.done end; return x.o < y.o end)
    local kd, tp, id, o = {}, {}, {}, {}
    for _, t in ipairs(w) do id[t.rid] = true end
    for _, t in ipairs(w) do if t.p and id[t.p] then local k = kd[t.p] or {}; kd[t.p] = k; k[#k + 1] = t else tp[#tp + 1] = t end end
    local function ad(t, d) o[#o + 1] = { text = t.text, done = t.done, rid = t.rid, depth = math.min(d, 2), due = t.due, rec = t.rec }; if kd[t.rid] then for _, c in ipairs(kd[t.rid]) do ad(c, d + 1) end end end
    for _, t in ipairs(tp) do ad(t, 0) end; return o
  end

  local function fp(s)
    local o, c, i = {}, '', 1
    while i <= #s do
      local h = s:sub(i, i)
      if h == '\\' and i < #s then c = c .. s:sub(i, i + 1); i = i + 1
      elseif h == ',' then c = c:gsub('^%s+', ''):gsub('%s+$', ''); if c ~= '' then o[#o + 1] = c end; c = ''
      else c = c .. h end; i = i + 1
    end
    c = c:gsub('^%s+', ''):gsub('%s+$', ''); if c ~= '' then o[#o + 1] = c end; return o
  end

  local function qtd(a, on)
    local ps, ts = {}, {}
    local function pg(p, sk, cu, df, o)
      o = o or {}
      snd({ url = U1 .. p .. '?limit=50' .. (o.m or '') .. (cu and ('&cursor=' .. ue(cu)) or ''), headers = hd(a) }, function(r)
        if off(r) then return false end
        local d = r.status == 200 and jd(r.body) or nil
        if type(d) ~= 'table' and o.e then o.e(r.status); return end
        if r.status == 401 or r.status == 403 then fl(a, 'token not accepted'); return false end
        if type(d) ~= 'table' then fl(a, 'HTTP ' .. tostring(r.status)); return false end
        for _, x in ipairs(type(d.results) == 'table' and d.results or {}) do sk[#sk + 1] = x end
        local n = st(d.next_cursor)
        if n and n ~= '' and #sk < (o.x or 2000) then qh(a.id, pg, p, sk, n, df, o) elseif df then df() end
      end)
    end
    local function ff(f, nm, pu)
      local pt, rw, sn, er = fp(f.query), {}, {}, nil
      local function stp(k, lg)
        local sk = {}
        local function dn()
          if pt[k + 1] then qh(a.id, stp, k + 1, f.lang); return end
          table.sort(rw, function(x, y) if x.a ~= y.a then return x.a < y.a end; if x.p ~= y.p then return x.p > y.p end; return x.n < y.n end)
          local it = {}; for i = 1, math.min(#rw, 100) do local t = rw[i]; it[i] = { text = t.text, done = false, rid = t.rid, depth = 0, due = t.due, rec = t.rec, proj = t.proj } end
          pu({ acc = a.id, src = 'todoist', rid = f.rid, name = f.name, filter = true, query = f.query, lang = f.lang, err = er, items = it })
        end
        pg('/tasks/filter', sk, nil, function()
          for _, t in ipairs(sk) do
            local i = st(t.id)
            if i and not sn[i] and type(t.content) == 'string' and t.checked ~= true then
              sn[i] = true; local du = type(t.due) == 'table' and st(t.due.date) or nil
              rw[#rw + 1] = { text = t.content, rid = i, due = du and du:sub(1, 10) or nil, rec = (type(t.due) == 'table' and t.due.is_recurring == true) and st(t.due.string) or nil,
                              proj = nm[st(t.project_id) or ''], a = (du or '9999'):sub(1, 10), p = tonumber(t.priority) or 1, n = #rw }
            end
          end; dn()
        end, { m = '&query=' .. ue(pt[k]) .. (lg and ('&lang=' .. ue(lg)) or ''), x = 100, e = function(s)
          if s == 400 and lg then qh(a.id, stp, k, nil); return end
          er = s == 400 and 'refused' or ('HTTP ' .. tostring(s)); dn()
        end })
      end; stp(1, f.lang)
    end
    local function ol(fi) local o = {}; for _, l in ipairs(L) do if l.acc == a.id and (l.filter == true) == fi then o[#o + 1] = l end end; return o end
    if on and on:sub(1, 2) == 'f:' then
      local f = fnd(a.id, on); if not (f and f.query and #fp(f.query) > 0) then return end
      local nm = {}; for _, l in ipairs(ol(false)) do nm[l.rid or ''] = l.name end
      qt(a.id, ff, f, nm, function(nw) for _, l in ipairs(L) do if l.acc == a.id then if l == f and nw.err then nw.items = f.items end; F[#F + 1] = l == f and nw or l end end; G[a.id] = true end)
      return
    end
    qt(a.id, pg, '/projects', ps)
    qt(a.id, pg, '/tasks', ts, nil, function()
      local by = {}
      for _, t in ipairs(ts) do
        local p = st(t.project_id)
        if p and type(t.content) == 'string' then
          by[p] = by[p] or {}; local du = type(t.due) == 'table' and st(t.due.date) or nil
          by[p][#by[p] + 1] = { text = t.content, done = t.checked == true, rid = st(t.id), p = st(t.parent_id), o = tonumber(t.child_order) or 0,
                                due = du and du:sub(1, 10) or nil, rec = (type(t.due) == 'table' and t.due.is_recurring == true) and st(t.due.string) or nil }
        end
      end
      local pl = {}; for _, p in ipairs(ps) do if p.is_archived ~= true and type(p.name) == 'string' then pl[#pl + 1] = p end end
      table.sort(pl, function(x, y) if (x.inbox_project == true) ~= (y.inbox_project == true) then return x.inbox_project == true end; return (tonumber(x.child_order) or 0) < (tonumber(y.child_order) or 0) end)
      for _, p in ipairs(pl) do local i = st(p.id); F[#F + 1] = { acc = a.id, src = 'todoist', rid = i, name = p.name, items = tr(by[i] or {}, false) } end
      G[a.id] = true; if on then for _, l in ipairs(ol(true)) do F[#F + 1] = l end end
    end)
    if on then return end
    qt(a.id, snd, { url = U1 .. '/sync', method = 'POST', headers = { authorization = 'Bearer ' .. (a.token or ''), ['content-type'] = 'application/x-www-form-urlencoded' },
                    body = 'sync_token=*&resource_types=%5B%22filters%22%2C%22user%22%5D' }, function(r)
      if off(r) then return false end
      local d = r.status == 200 and jd(r.body) or nil
      if type(d) ~= 'table' then E[a.id] = 'filters HTTP ' .. tostring(r.status); for _, l in ipairs(ol(true)) do F[#F + 1] = l end; return end
      local lg = type(d.user) == 'table' and st(d.user.lang) or nil; if lg == 'en' then lg = nil end
      local nm, fs = {}, {}; for _, p in ipairs(ps) do nm[st(p.id) or ''] = st(p.name) end
      for _, f in ipairs(type(d.filters) == 'table' and d.filters or {}) do
        local i, n, u = st(f.id), st(f.name), st(f.query)
        if i and n and u and f.is_deleted ~= true and f.is_frozen ~= true and #fp(u) > 0 then
          fs[#fs + 1] = { rid = 'f:' .. i, name = n, query = u, lang = lg, s = f.is_favorite == true, o = tonumber(f.item_order) or 0, k = st(f.order_key) or '', n = #fs }
        end
      end
      table.sort(fs, function(x, y) if x.s ~= y.s then return x.s end; if x.o ~= y.o then return x.o < y.o end; if x.k ~= y.k then return x.k < y.k end; return x.n < y.n end)
      for i = math.min(#fs, 10), 1, -1 do
        local f = fs[i]
        qh(a.id, ff, f, nm, function(nw) local w = nw.err and nw.err:find('HTTP', 1, true) and fnd(a.id, f.rid); if w and #nw.items == 0 then nw.items = w.items end; F[#F + 1] = nw end)
      end
    end)
  end

  local function api(a, u, f, q, r)
    snd({ url = u, headers = hd(a) }, function(x)
      if off(x) then return false end
      if (x.status == 401 or (a.src == 'ticktick' and x.status == 403)) and not r and (a.src == 'google' or (a.tt_refresh or '') ~= '') then
        if a.src == 'google' then a.g_access = nil end
        qh(a.id, tk, a, function() api(a, u, f, q, true) end, true); return
      end
      local d = jd(x.body)
      if x.status ~= 200 or type(d) ~= 'table' then if q then return end; fl(a, (x.status == 401 or x.status == 403) and 'token not accepted' or ('HTTP ' .. tostring(x.status))); return false end
      f(d)
    end)
  end

  local function qtt(a)
    local ps, e, t = {}, ns(); local of = 0
    if t and tonumber(t.hour) then
      local o = (tonumber(t.hour) * 3600 + (tonumber(t.minute) or 0) * 60 + (tonumber(t.second) or 0) - e % 86400) % 86400
      if o > 50400 then o = o - 86400 end; of = math.floor(o / 900 + 0.5) * 900
    end
    local function ld(p)
      api(a, U4 .. '/project/' .. ue(p.id) .. '/data', function(d)
        local rw = {}
        for _, k in ipairs(type(d.tasks) == 'table' and d.tasks or {}) do
          if type(k) == 'table' and type(k.title) == 'string' and k.title:match('%S') then
            local rf = st(k.repeatFlag) or ''; local f = rf:match('FREQ=(%u+)'); local u = TU[f or '']
            local rc = u and (tonumber(rf:match('INTERVAL=(%d+)')) or 1) or nil
            local y, mo, dy, h, mi, sg, hh, mm = (st(k.dueDate) or ''):match('^(%d+)%-(%d+)%-(%d+)T(%d+):(%d+):(%d+)[%.%d]*([%+%-]%d%d):?(%d%d)')
            local du
            if y and env.days_from_civil then
              local tz = tonumber(hh) * 3600 + (hh:sub(1, 1) == '-' and -1 or 1) * tonumber(mm) * 60
              local ly, lm, ld2 = env.civil((env.days_from_civil(tonumber(y), tonumber(mo), tonumber(dy)) * 86400 + tonumber(h) * 3600 + tonumber(mi) * 60 + tonumber(sg) - tz + of) // 86400)
              du = string.format('%04d-%02d-%02d', ly, lm, ld2)
            end
            rw[#rw + 1] = { text = k.title, done = tonumber(k.status) == 2, rid = st(k.id), p = st(k.parentId), o = tonumber(k.sortOrder) or 0, due = du,
                            rec = u and (rc == 1 and ('every ' .. u) or ('every ' .. rc .. ' ' .. u .. 's')) or (f and 'repeats' or nil) }
          end
        end
        p.items = tr(rw, false)
      end, p.id == 'inbox')
    end
    local function dn() for _, p in ipairs(ps) do if p.items then F[#F + 1] = { acc = a.id, src = 'ticktick', rid = p.id, name = p.name, items = p.items } end end; G[a.id] = true; nx() end
    qt(a.id, tk, a, function()
      api(a, U4 .. '/project', function(d)
        ps[1] = { id = 'inbox', name = 'Inbox' }
        for _, p in ipairs(d) do if type(p) == 'table' and st(p.id) and type(p.name) == 'string' and p.closed ~= true then ps[#ps + 1] = { id = st(p.id), name = p.name } end end
        qh(a.id, dn); for i = #ps, 1, -1 do qh(a.id, ld, ps[i]) end
      end)
    end)
  end

  local function qgg(a)
    local gl = {}
    local function dn() for _, g in ipairs(gl) do F[#F + 1] = { acc = a.id, src = 'google', rid = g.id, name = g.t, items = g.i or {} } end; G[a.id] = true; nx() end
    local function tp(g, it, t2)
      api(a, U2 .. '/lists/' .. ue(g.id) .. '/tasks?maxResults=100&showCompleted=true&showHidden=false&fields=items(id%2Ctitle%2Cstatus%2Cparent%2Cposition%2Cdue)%2CnextPageToken' .. (t2 and ('&pageToken=' .. ue(t2)) or ''), function(r)
        for _, x in ipairs(type(r.items) == 'table' and r.items or {}) do
          local ti = st(x.title)
          if ti and ti:match('%S') then it[#it + 1] = { text = ti, done = x.status == 'completed', rid = st(x.id), p = st(x.parent), o = st(x.position) or '', due = st(x.due) and st(x.due):sub(1, 10) or nil } end
        end
        local n = st(r.nextPageToken); if n and #it < 2000 then qh(a.id, tp, g, it, n); return end; g.i = tr(it, true)
      end)
    end
    local function lp(t2)
      api(a, U2 .. '/users/@me/lists?maxResults=100&fields=items(id%2Ctitle)%2CnextPageToken' .. (t2 and ('&pageToken=' .. ue(t2)) or ''), function(d)
        for _, x in ipairs(type(d.items) == 'table' and d.items or {}) do if st(x.id) then gl[#gl + 1] = { id = st(x.id), t = st(x.title) or 'Tasks' } end end
        local n = st(d.nextPageToken); if n then qh(a.id, lp, n); return end
        qh(a.id, dn); for i = #gl, 1, -1 do qh(a.id, tp, gl[i], {}, nil) end
      end)
    end
    qt(a.id, tk, a, function() lp(nil) end)
  end

  local function fs()
    for _, l in ipairs(L) do if not G[l.acc] and ga(l.acc) then F[#F + 1] = l end end
    local od, ix = {}, {}; for i, a in ipairs(A) do od[a.id] = i end; for i, l in ipairs(F) do ix[l] = i end
    table.sort(F, function(x, y) local a, b = od[x.acc] or 99, od[y.acc] or 99; return a ~= b and a < b or ix[x] < ix[y] end)
    L = F
    for _, o in ipairs(P) do
      if o.op == 'add' then local l = fnd(o.acc, o.list); if l then l.items[#l.items + 1] = { text = o.text, done = false, depth = 0 } end
      else mrk(o.acc, o.src, o.list, o.item, o.op == 'close') end
    end
    local s, t = ns(); K.write('remote_synced.txt', tostring(s))
    local hm = (t and tonumber(t.hour)) and string.format('%02d:%02d', tonumber(t.hour), tonumber(t.minute) or 0) or 'now'
    local n = 0; for _ in pairs(E) do n = n + 1 end
    fin('Synced ' .. hm .. (#P > 0 and (', ' .. #P .. ' waiting') or '') .. (n > 0 and (', ' .. n .. ' failed') or ''))
  end

  function R.sync(on, r)
    if B or not R.configured() then return end
    if not ctx.net then S = 'No network access'; return end
    B, Q, F, G, E, S = true, {}, {}, {}, {}, 'Syncing...'
    pcall(ctx.net.keep_wifi, ctx.net, 60000)
    for _, a in ipairs(A) do
      if ry(a) and (not on or a.id == on) then
        for _, o in ipairs(P) do if o.acc == a.id then qt(a.id, rop, a, o) end end
        if a.src == 'todoist' then qtd(a, r) elseif a.src == 'ticktick' then qtt(a) else qgg(a) end
      end
    end
    qt(nil, fs); nx()
  end

  local function fc() T = false; R.sync() end
  local function ps(o) P[#P + 1] = o; sl(); env.changed(); if not T then T = true; pcall(ctx.after, ctx, 2500, fc) end end
  function R.tick(l, t)
    if not t.rid then return end
    t.done = not t.done; mrk(l.acc, l.src, l.rid, t.rid, t.done)
    for i, o in ipairs(P) do if o.acc == l.acc and o.item == t.rid and (o.op == 'close' or o.op == 'reopen') then table.remove(P, i); sl(); env.changed(); return end end
    ps({ acc = l.acc, src = l.src, op = t.done and 'close' or 'reopen', list = l.rid, item = t.rid })
  end
  function R.add(l, x) if l.filter then return end; l.items[#l.items + 1] = { text = x, done = false, depth = 0 }; ps({ acc = l.acc, src = l.src, op = 'add', list = l.rid, text = x }) end

  function R.due_status(t)
    local y, m, d = (t.due or ''):match('^(%d%d%d%d)%-(%d%d)%-(%d%d)')
    local s = t.rec or nil; if not y or not env.days_from_civil then return s end
    local dy = env.days_from_civil(tonumber(y), tonumber(m), tonumber(d)); local lt = env.local_day() - dy
    local _, mo, da = env.civil(dy); local dl = WD[(dy + 4) % 7 + 1] .. ' ' .. da .. ' ' .. MO[mo]
    local w = lt > 0 and ('late ' .. lt .. (lt == 1 and ' day' or ' days')) or (lt == 0 and 'due today' or ('due ' .. dl))
    return s and (s .. ', ' .. w) or w
  end
  function R.item_menu(l, t) K.show({ title = K.short(t.text, 40), lines = { R.due_status(t) or '', 'From ' .. R.label(l) .. ': tick here.' }, rows = { { { 'Close', K.close } } } }) end
  function R.list_menu(l, lk, ev)
    local et = ev == 0 and 'not synced' or ('every ' .. (ev < 60 and (ev .. 'm') or ((ev // 60) .. 'h')))
    K.show({
      title = l.name, lines = { 'From ' .. R.label(l) .. '.', lk and ('Lock screen (' .. et .. ').') or 'Lock screen: off.' },
      rows = { { { lk and 'Lock screen off' or 'Lock screen', 1 }, { 'Close', 0 } } },
      on = function(a)
        K.close(); if a ~= 1 then return end; if lk then env.set_lock(l); return end
        local r = {}; for k = 1, #EV, 2 do r[#r + 1] = { { EV[k][2], EV[k][1] }, { EV[k + 1][2], EV[k + 1][1] } } end
        K.show({ title = 'Lock: ' .. l.name, lines = { 'Sync interval:' }, rows = r, on = function(m) K.close(); env.set_lock(l, m) end })
      end
    })
  end
  function R.sources()
    local sd, dr = R.import_files(), K.files_dir('AppFiles/tasks')
    local ls, hs = { sd or 'Remote lists appear after yours.' }, {}
    for _, a in ipairs(A) do hs[a.src] = true; ls[#ls + 1] = R.label(a) .. ': ' .. (E[a.id] or (ry(a) and 'set up.') or ('put ' .. a.id .. '.txt in ' .. dr)) end
    if not hs.todoist then ls[#ls + 1] = 'Todoist: enter token or put todoist.txt in ' .. dr end
    if not hs.google then ls[#ls + 1] = 'Google Tasks: put google.txt in ' .. dr end
    if not hs.ticktick then ls[#ls + 1] = 'TickTick: put ticktick.txt in ' .. dr end
    K.show({
      title = 'Todoist, Google, TickTick', lines = ls, on_close = env.unload,
      rows = { { { 'Todoist token', 1 }, { 'Read files', 2 } }, { { 'Remove', 3, #A > 0 }, { 'Close', 0 } } },
      on = function(a)
        if a == 0 then K.close()
        elseif a == 1 then
          K.close()
          ctx.input:text({ title = 'Todoist API token', text = '', max_bytes = 128, secret = true }, function(_, t)
            t = (t or ''):gsub('%s', '')
            if t ~= '' then R.set_todoist(t); env.set_msg('Todoist: syncing...'); R.sync() elseif env.unload then env.unload() end; K.refresh()
          end)
        elseif a == 2 then K.close(); env.set_msg(R.import_files() or ('No file in ' .. dr)); if R.configured() then R.sync() elseif env.unload then env.unload() end
        elseif a == 3 then
          local r = {}; for k, c in ipairs(A) do local rw = r[(k - 1) // 2 + 1] or {}; r[(k - 1) // 2 + 1] = rw; rw[#rw + 1] = { R.label(c), c.id } end
          r[#r + 1] = { { 'Cancel', '' } }
          K.show({ title = 'Remove account?', lines = { 'Service unchanged.' }, rows = r, on_close = env.unload,
                   on = function(i) K.close(); if i ~= '' then local n = R.label(i); R.remove(i); env.set_msg(n .. ' removed.'); if env.unload then env.unload() end end end })
        end
      end
    })
    if sd and R.configured() then R.sync() end
  end
  return R
end
