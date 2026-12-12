package.path = arg[1] .. "/?.lua;" .. package.path
package.loaded.device = {screen={}}
package.loaded["ffi/blitbuffer"]={}
local Dialogue = require("dialoghighlight_text")
local function equal(a,b) assert(a==b) end
local function chars(text)
    local tokens = {}
    for token in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        tokens[#tokens + 1] = token
    end
    return tokens
end

local function textNode(index, text, inline)
    return { path = "/body/p[" .. index .. "]" .. (inline or "") .. "/text()", text = text }
end

-- Simulate pagination without splitting paragraphs.
local function book(nodes, pages)
    local index = {}
    local d = { _document = {} }
    for i, node in ipairs(nodes) do
        index[node.path] = i
        node.chars = chars(node.text or "")
    end
    local function split(pointer)
        local path, offset = pointer:match("^(.*)%.(%d+)$")
        return index[path], tonumber(offset)
    end
    function d._document:getPageXPointer(page, internal)
        equal(internal, true)
        return pages[page] or ""
    end
    function d:getTextFromXPointer(pointer)
        local i = split(pointer)
        return nodes[i].text
    end
    function d:getPrevVisibleChar(pointer)
        local i, offset = split(pointer)
        if offset > 0 then return nodes[i].path .. "." .. (offset - 1) end
        local previous = nodes[i - 1]
        return previous and previous.path .. "." .. #previous.chars
    end
    function d:getNextVisibleChar(pointer)
        local i, offset = split(pointer)
        if not i then return nodes[1] and nodes[1].path .. ".0" end
        if offset < #nodes[i].chars then return nodes[i].path .. "." .. (offset + 1) end
        local next_node = nodes[i + 1]
        return next_node and next_node.path .. ".0"
    end
    function d:compareXPointers(first, last)
        local i, a = split(first)
        local j, b = split(last)
        local diff = i == j and b - a or j - i
        return diff == 0 and 0 or (diff > 0 and 1 or -1)
    end
    return d
end

local nodes, pages, size = {}, {}, 0
for line in io.lines() do
    local i = #nodes + 1
    nodes[i] = textNode(i,line)
    if size == 0 or size + #line > 1900 then
        pages[#pages+1] = nodes[i].path .. ".0"
        size = 0
    end
    size = size + #line
end
local d = book(nodes,pages)
local history, page
local function idx(p) return tonumber(p:match("%[(%d+)%]")) end
local pointers
function d:getScreenBoxesFromPositions(a,b)
    if idx(a) < idx(pages[page]) or (pages[page+1] and idx(a) >= idx(pages[page+1])) then return {} end
    pointers[#pointers+1]={a,b}
    return {{w=1,h=1}}
end
local times={}
local graph
if Dialogue.scanBook then
    local start = os.clock()
    graph = Dialogue.scanBook(d, function() end)
    io.stderr:write(("Index %.4fs, %d speakers, %d edges\n"):format(os.clock()-start,#graph.order,graph.edges))
end
for pass=1,6 do
    collectgarbage()
    history=nil
    local start=os.clock()
    local count,known=0,0
    for i=1,#pages do
        page=i
        pointers={}
        local boxes
        boxes,history=Dialogue.getBoxes(d,i,1,true,history,graph)
        for _,p in ipairs(pointers) do
            local name=history.quotes[p[1]]
            count=count+1
            if name then known=known+1 end
            if pass==1 then print(idx(p[1]),p[1]:match("%.(%d+)$"),p[2]:match("%.(%d+)$"),name or "?") end
        end
    end
    if pass>1 then times[#times+1]=os.clock()-start end
    if pass==6 then
        table.sort(times)
        io.stderr:write(string.format("%s: %d pages %d/%d median %.4fs range %.4f-%.4f\n",arg[1],#pages,known,count,times[3],times[1],times[5]))
    end
end

