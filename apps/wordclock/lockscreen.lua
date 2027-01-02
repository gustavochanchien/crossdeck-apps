local W, H = 480, 800
local GRIDS = {
  en = {
    rows = { 'ITLISASAMPM', 'ACQUARTERDC', 'TWENTYFIVEX', 'HALFSTENFTO', 'PASTERUNINE', 'ONESIXTHREE', 'FOURFIVETWO', 'EIGHTELEVEN', 'SEVENTWELVE', 'TENSEOCLOCK' },
    words = { IT = 112, IS = 142, A = 211, QUARTER = 237, TWENTY = 316, FIVE_M = 374, HALF = 414, TEN_M = 463, TO = 4102, PAST = 514, ['9'] = 584, ['1'] = 613, ['6'] = 643, ['3'] = 675, ['4'] = 714, ['5'] = 754, ['2'] = 793, ['8'] = 815, ['11'] = 866, ['7'] = 915, ['12'] = 966, ['10'] = 1013, OCLOCK = 1066 },
  },
  de = {
    rows = { 'ESKISTAFÜNF', 'ZEHNZWANZIG', 'DREIVIERTEL', 'VORFUNKNACH', 'HALBAELFÜNF', 'EINSXAMZWEI', 'DREIPMJVIER', 'SECHSNLACHT', 'SIEBENZWÖLF', 'ZEHNEUNKUHR' },
    words = { ES = 112, IST = 143, ['FÜNF_M'] = 184, ZEHN_M = 214, ZWANZIG = 257, VIERTEL = 357, VOR = 413, NACH = 484, HALB = 514, ['11'] = 563, ['5'] = 584, ['1'] = 614, EIN = 613, ['2'] = 684, ['3'] = 714, ['4'] = 784, ['6'] = 815, ['8'] = 884, ['7'] = 916, ['12'] = 975, ['10'] = 1014, ['9'] = 1044, UHR = 1093 },
  },
  tr = {
    rows = { 'SAATSONUEONA', 'BİRİZBİRETNA', 'İKİYİAİKİYEU', 'ÜÇÜKÜÇESDÖRT', 'DÖRDÜHDÖRDEE', 'BEŞİRBEŞELMR', 'ALTIYIALTIYA', 'YEDİYİYEDİYE', 'SEKİZİSEKİZE', 'DOKUZUDOKUZA', 'YARIMRBUÇUKM', 'YİRMİUBEŞMON', 'ÇEYREKKLMRST', 'GEÇİYORMVART' },
    words = { SAAT = 114, ONU = 163, ONA = 1103, ['BİRİ'] = 214, ['BİRE'] = 264, ['İKİYİ'] = 315, ['İKİYE'] = 375, ['ÜÇÜ'] = 413, ['ÜÇE'] = 453, ['DÖRT'] = 494, ['DÖRDÜ'] = 515, ['DÖRDE'] = 575, ['BEŞİ'] = 614, ['BEŞE'] = 664, ALTIYI = 716, ALTIYA = 776, ['YEDİYİ'] = 816, ['YEDİYE'] = 876, ['SEKİZİ'] = 916, ['SEKİZE'] = 976, DOKUZU = 1016, DOKUZA = 1076, YARIM = 1115, ['BUÇUK'] = 1175, ['YİRMİ'] = 1215, ['BEŞ'] = 1273, ON = 12112, ['ÇEYREK'] = 1316, ['GEÇİYOR'] = 1417, VAR = 1493, ['BİR'] = 213, ['İKİ'] = 313, ['ÜÇ'] = 412, ['BEŞ_H'] = 613, ALTI = 714, ['YEDİ'] = 814, ['SEKİZ'] = 915, DOKUZ = 1015, ON_H = 162 },
  },
}
local function unpack_w(v)
  if v == 4102 then return 4, 10, 2 elseif v == 1103 then return 1, 10, 3 elseif v == 12112 then return 12, 11, 2 end
  return v // 100, (v // 10) % 10, v % 10
end
local EN_M = { [5] = { 'FIVE_M' }, [10] = { 'TEN_M' }, [15] = { 'A', 'QUARTER' }, [20] = { 'TWENTY' }, [25] = { 'TWENTY', 'FIVE_M' }, [30] = { 'HALF' } }
local DE_M = { [5] = 'FÜNF_M', [10] = 'ZEHN_M', [15] = 'VIERTEL', [20] = 'ZWANZIG' }
local TR_M = { [5] = { 'BEŞ' }, [10] = { 'ON' }, [15] = { 'ÇEYREK' }, [20] = { 'YİRMİ' }, [25] = { 'YİRMİ', 'BEŞ' } }
local TR_B = { 'BİR', 'İKİ', 'ÜÇ', 'DÖRT', 'BEŞ_H', 'ALTI', 'YEDİ', 'SEKİZ', 'DOKUZ', 'ON_H' }
local TR_A = { 'BİRİ', 'İKİYİ', 'ÜÇÜ', 'DÖRDÜ', 'BEŞİ', 'ALTIYI', 'YEDİYİ', 'SEKİZİ', 'DOKUZU', 'ONU' }
local TR_D = { 'BİRE', 'İKİYE', 'ÜÇE', 'DÖRDE', 'BEŞE', 'ALTIYA', 'YEDİYE', 'SEKİZE', 'DOKUZA', 'ONA' }

local t, lang = nil, 'en'
local function h12(h) local x = h % 12; return x == 0 and 12 or x end
local function app(a, b) for _, w in ipairs(b) do a[#a + 1] = w end; return a end
local function trh(f, n) return n <= 10 and { f[n] } or { 'ON_H', f[n - 10] } end
local function sent(lg, hh, mm)
  local m5, hr, nx = mm - mm % 5, h12(hh), h12(hh + 1)
  if lg == 'de' then
    local w = { 'ES', 'IST' }
    if m5 == 0 then return app(w, { hr == 1 and 'EIN' or tostring(hr), 'UHR' })
    elseif m5 <= 20 then return app(w, { DE_M[m5], 'NACH', tostring(hr) })
    elseif m5 == 25 then return app(w, { 'FÜNF_M', 'VOR', 'HALB', tostring(nx) })
    elseif m5 == 30 then return app(w, { 'HALB', tostring(nx) })
    elseif m5 == 35 then return app(w, { 'FÜNF_M', 'NACH', 'HALB', tostring(nx) }) end
    return app(w, { DE_M[60 - m5], 'VOR', tostring(nx) })
  elseif lg == 'tr' then
    local w = { 'SAAT' }
    if m5 == 0 then return app(w, trh(TR_B, hr))
    elseif m5 == 30 then return hr == 12 and app(w, { 'YARIM' }) or app(app(w, trh(TR_B, hr)), { 'BUÇUK' })
    elseif m5 < 30 then return app(app(app(w, trh(TR_A, hr)), TR_M[m5]), { 'GEÇİYOR' }) end
    return app(app(app(w, trh(TR_D, nx)), TR_M[60 - m5]), { 'VAR' })
  end
  local w = { 'IT', 'IS' }
  if m5 == 0 then return app(w, { tostring(hr), 'OCLOCK' })
  elseif m5 <= 30 then return app(app(w, EN_M[m5]), { 'PAST', tostring(hr) }) end
  return app(app(w, EN_M[60 - m5]), { 'TO', tostring(nx) })
end
local function fpx(px) local F = ctx.fonts; if not F then return nil end; local o, f = pcall(F.size, F, px); return (o and f) or (px >= 30 and F.large or (px >= 22 and F.medium or F.small)) end

function on_load()
  local c = ctx.clock; local o, v = c and pcall(c.now, c) or false, nil
  t = (o and type(v) == 'table' and v.valid and v.hour) and v or nil
  local st = ctx.storage; local os, s = st and pcall(st.read, st, 'settings.txt') or false, nil
  local l = (os and type(s) == 'string') and s:match('lang=(%a+)') or nil
  lang = (l and GRIDS[l]) and l or 'en'
end
function on_draw(_, g)
  if not g then return end
  g:clear(0)
  if not t then g:text(W // 2, H // 2, 'Word Clock: clock not set.', { font = fpx(24), align = 'center' }); return end
  local gr = GRIDS[lang]; local rs = #gr.rows; local cs = utf8.len(gr.rows[1])
  local cw = (W - 24) // cs; local ch = math.min(math.floor(cw * 1.3), (H - 100) // rs)
  local gx, gy = (W - cw * cs) // 2, 30 + ((H - 100) - ch * rs) // 2
  local lit = {}
  for _, k in ipairs(sent(lang, t.hour, t.minute)) do
    local p = gr.words[k]
    if p then
      local wr, wc, wl = unpack_w(p)
      for c = wc, wc + wl - 1 do lit[(wr - 1) * cs + c] = true end
      g:rect(gx + (wc - 1) * cw + 1, gy + (wr - 1) * ch + 3, wl * cw - 2, ch - 6, { fill = true, radius = 6 })
    end
  end
  local sm, bg = fpx(math.max(16, math.floor(cw * 0.48))), fpx(math.max(18, math.floor(cw * 0.7)))
  local OS, OB = { font = sm, align = 'center', valign = 'middle' }, { font = bg, align = 'center', valign = 'middle', color = 0 }
  for r = 1, rs do
    local c = 0
    for _, cp in utf8.codes(gr.rows[r]) do
      c = c + 1; local chs = utf8.char(cp)
      local x, y = gx + (c - 1) * cw + cw // 2, gy + (r - 1) * ch + ch // 2
      if lit[(r - 1) * cs + c] then g:text(x, y, chs, OB); g:text(x + 1, y, chs, OB) else g:text(x, y, chs, OS) end
    end
  end
  local dy = gy + ch * rs + 30
  for k = 1, 4 do g:circle(W // 2 - 51 + (k - 1) * 34, dy, 7, { fill = k <= t.minute % 5, line_width = 2 }) end
end
