-- Pandoc 3 custom writer. Return a single JSON record, never terminal escapes.
local width = pandoc.layout.real_length
local stringify = pandoc.utils.stringify
-- Lua patterns operate on bytes. Some macOS locales classify 0xA0 as %s,
-- including the final byte of 你. Never replace part of a UTF-8 character.
local space = "[ \t\r\n\v\f]"
local function source(el, fallback)
  local loc = el.attributes and el.attributes["data-pos"] or ""
  local start
  for n in loc:gmatch("(%d+):%d+%-") do
    start = math.min(start or math.huge, tonumber(n))
  end
  return start or fallback
end

function Writer(doc, opts)
  local lines, origins, styles, anchors = {}, {}, {}, {}
  -- Pandoc counts Unicode code points. Keep runs in character coordinates
  -- and convert to Vim byte columns only on the active line.
  local chars = 0
  local function column(el)
    local pos = el and el.attributes and el.attributes["data-pos"] or ""
    return tonumber(pos:match("^%d+:(%d+)"))
  end
  local function anchor(col, text)
    if not col or text == "" then return end
    local key = tostring(#origins)
    local runs = anchors[key] or {}
    local last = runs[#runs]
    local size = utf8.len(text)
    if last and last[1]+last[3] == col and last[2]+last[3] == chars+1 then
      last[3] = last[3]+size
    else
      runs[#runs+1] = {col, chars+1, size}
    end
    anchors[key] = runs
  end
  local parts, bytes, pending = {}, 0, ""
  local function add(text, style)
    text = text:gsub("[\r\n]", " "):gsub("[%z\1-\8\11-\31\127]", "")
    if text == "" then return end
    if style then
      styles[style] = styles[style] or {}
      local spans = styles[style]
      local row = #origins
      local last = spans[#spans]
      if last and last[1] == row and last[4] == bytes + 1 then
        last[4] = bytes + #text + 1
      else
        -- Vim text properties use one-based, end-exclusive UTF-8 byte columns.
        spans[#spans+1] = {row, bytes+1, row, bytes+#text+1}
      end
    end
    chars = chars + utf8.len(text)
    parts[#parts+1], bytes = text, bytes + #text
  end
  local function flush()
    if #origins > #lines then lines[#lines+1] = table.concat(parts) end
    parts, bytes, chars = {}, 0, 0
  end
  local function row(n, prefix)
    flush()
    -- Preserve omitted rows (blank lines, front matter, fence boundaries).
    for missing = (origins[#origins] or 0)+1, n-1 do
      origins[#origins+1], lines[#lines+1] = missing, ""
    end
    origins[#origins+1] = math.max(origins[#origins] or 1, n)
    add(prefix or "", "Muted")
    if pending ~= "" then
      add(pending, pending == "☑ " and "Done" or "Marker")
      pending = ""
    end
  end

  local emphasis = {Strong="Bold", Emph="Italic", Strikeout="Strike", Link="Link"}
  local function inline(items, style, cont, start)
    for _, el in ipairs(items) do
      local kind = el.t
      if kind == "SoftBreak" or kind == "LineBreak" then
        row(origins[#origins]+1, cont)
      elseif kind == "Str" then anchor(start, el.text) add(el.text, style)
      elseif kind == "Space" then anchor(start, " ") add(" ", style)
      elseif kind == "Math" or kind == "Code" then
        local col = column(el) or start
        if col then anchor(col+1, el.text) end
        add(el.text, "Code")
      elseif kind == "Image" then
        local caption = stringify(el.caption)
        add("▧ ", "Link")
        local col = column(el)
        if col then anchor(col+2, caption) end
        add(caption ~= "" and caption or el.src, "Link")
      elseif kind == "Note" then add(" 〔" .. stringify(el.content) .. "〕", "Muted")
      elseif kind == "RawInline" then
        if el.text:lower():match("^<br" .. space .. "*/?>$") then row(origins[#origins], cont) end
      elseif kind == "Span" or emphasis[kind] then
        inline(el.content, emphasis[kind] or style, cont, column(el))
      else add(stringify(el), style) end
    end
  end

  local function grid(el, n, prefix)
    local rows, widths = {}, {}
    local function collect(group, header)
      for _, r in ipairs(group) do
        local cells, starts = {}, {}
        for i, cell in ipairs(r.cells) do
          local s = stringify(cell.contents):gsub(space .. "+", " ")
          local para = cell.contents[1]
          starts[i] = column(para and para.content[1])
          cells[i] = s
          widths[i] = math.max(widths[i] or 1, width(s))
        end
        rows[#rows+1] = {cells=cells, starts=starts, header=header}
      end
    end
    collect(el.head.rows, true)
    for _, body in ipairs(el.bodies) do collect(body.body, false) end
    local specs = el.colspecs
    for _, r in ipairs(rows) do
      row(n, prefix)
      add("│ ", "Muted")
      for i, s in ipairs(r.cells) do
        local pad = widths[i] - width(s)
        local align = specs[i][1]
        local left = align == "AlignRight" and pad or align == "AlignCenter" and pad//2 or 0
        add((" "):rep(left))
        anchor(r.starts[i], s)
        add(s, r.header and "Bold" or nil)
        add((" "):rep(pad-left))
        add(i == #r.cells and " │" or " │ ", "Muted")
      end
      n = n+1
      if r.header then
        row(n, prefix)
        local div = {}
        for i, w in ipairs(widths) do div[i] = ("─"):rep(w+2) end
        add("├" .. table.concat(div, "┼") .. "┤", "Muted")
        n = n+1
      end
    end
  end

  local blocks
  local function list(el, n, prefix)
    for i, item in ipairs(el.content) do
      local marker = el.t == "OrderedList" and (el.start+i-1) .. ". " or "• "
      local first = item[1]
      if first and first.t == "Plain" then
        local check = stringify(first)
        if check == "☐" or check == "☒" then
          marker = check == "☒" and "☑ " or "☐ "
          table.remove(item, 1)
        end
      end
      if pending ~= "" then row(n, prefix) end
      pending = marker
      blocks(item, n+i-1, prefix, prefix .. (" "):rep(width(marker)))
      if pending ~= "" then row(n+i-1, prefix) end
    end
  end
  blocks = function(items, fallback, prefix, cont, top)
    for i, el in ipairs(items) do
      local kind = el.t
      local n = source(el, fallback)
      local lead = i == 1 and prefix or cont
      if top and i > 1 and n > origins[#origins]+1 then row(n-1) end
      if kind == "Div" then
        blocks(el.content, n, lead, cont)
      elseif kind == "BlockQuote" then
        blocks(el.content, n, lead.."▎ ", cont.."▎ ")
      elseif kind == "OrderedList" or kind == "BulletList" then
        list(el, n, lead)
      elseif kind == "Header" then
        row(n, lead)
        add(({"▌ ", "◆ ", "◇ "})[el.level] or "› ", "Marker")
        inline(el.content, el.level == 1 and "Title" or "Heading", cont)
      elseif kind == "Plain" or kind == "Para" then
        row(n, lead)
        inline(el.content, nil, cont)
      elseif kind == "Table" then
        grid(el, n, lead)
      elseif kind == "HorizontalRule" then
        row(n, lead)
        add(("─"):rep(math.min(48, math.max(4, opts.columns-4))), "Muted")
      elseif kind == "CodeBlock" or kind == "RawBlock" then
        local lang = kind == "CodeBlock" and el.classes[1] or nil
        local pos = el.attributes and el.attributes["data-pos"] or ""
        local stop = tonumber(pos:match("%-(%d+):"))
        local _, breaks = el.text:gsub("\n", "")
        local fenced = kind == "CodeBlock" and stop and stop > n+breaks+1
        if fenced then
          row(n, lead)
          add("╭─ " .. (lang or "code"), "Muted")
          n, lead = n+1, cont
        end
        local body = fenced and n == stop-1 and "" or (el.text .. "\n")
        for s in body:gmatch("(.-)\n") do
          row(n, lead)
          add("│ ", "Muted")
          anchor(column(el) or 1, s)
          add(s, "Code")
          n, lead = n+1, cont
        end
        if fenced and n == stop-1 then
          row(n, cont)
          add("╰─", "Muted")
        end
      else
        row(n, lead)
        add(stringify(el))
      end
    end
  end
  blocks(doc.blocks, 1, "  ", "  ", true)
  if #origins == 0 then row(1) end
  flush()
  return pandoc.json.encode({lines=lines, origins=origins, styles=styles, anchors=anchors})
end
