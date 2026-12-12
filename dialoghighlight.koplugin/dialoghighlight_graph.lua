-- Per-reader index. Only pointers and identities survive the analysis passes.
local Speakers = require("dialoghighlight_speakers")
local Graph = {}
local COLOR_COUNT = Speakers.COLOR_COUNT
local owners = {his = "he", her = "she", their = "they"}
local body = {}
for part in ("head eyes face hair hand hands arm arms voice shoulders brow lips mouth fingers chin"):gmatch("%S+") do
    body[part] = true
end

-- Gather corroborating narration only for names confirmed by dialogue tags.
function Graph.narration(text, votes)
    local name, action, owner, part = text:match("^%s*(%u[%a'%-]+)%s+(%l+)%s+(%l+)%s+(%l+)")
    local p = owners[owner]
    if not p or not body[part] or not (action:match("ed$") or action:match("s$")) then return end
    name = name:lower()
    local counts = votes[name] or {}
    counts[p] = (counts[p] or 0) + 1
    votes[name] = counts
end

local function node(graph, name)
    local n = graph.nodes[name]
    if not n then
        n = {name = name, count = 0, neighbors = {}, first = #graph.order + 1}
        graph.nodes[name] = n
        graph.order[n.first] = n
    end
    return n
end

-- Count nearby speakers once per turn. Edge weights favor keeping frequent
-- conversation partners apart even when the cast exceeds the palette.
local function connect(graph, a, b)
    if a == b then return end
    local weight = a.neighbors[b] or 0
    if weight == 0 then graph.edges = graph.edges + 1 end
    a.neighbors[b], b.neighbors[a] = weight + 1, weight + 1
end

local function palette(graph, tick)
    -- Separate visual conflicts from conversation evidence. Two speakers
    -- can share a page without having spoken directly to each other.
    local conflicts, recent = {}, {}
    for _, r in ipairs(graph.ranges) do
        local n = graph.nodes[r.speaker]
        if n then
            conflicts[n] = conflicts[n] or {}
            for _, other in ipairs(recent) do
                local m = other.node
                if m ~= n and r.paragraph - other.at <= 10 then
                    local weight = (conflicts[n][m] or 0) + 1
                    conflicts[n][m], conflicts[m][n] = weight, weight
                end
            end
            recent[#recent + 1] = {node = n, at = r.paragraph}
            if #recent > 8 then table.remove(recent, 1) end
        end
        tick()
    end
    local ranked = {}
    for i, n in ipairs(graph.order) do ranked[i] = n end
    table.sort(ranked, function(a, b)
        if a.count == b.count then return a.first < b.first end
        return a.count > b.count
    end)
    local load = {}
    for c = 1, COLOR_COUNT do load[c] = 0 end
    for _, n in ipairs(ranked) do
        local score = {}
        for c = 1, COLOR_COUNT do score[c] = 0 end
        for neighbor, weight in pairs(conflicts[n] or n.neighbors) do
            local c = neighbor.color
            if c then score[c] = score[c] + weight end
        end
        local best = 1
        for c = 2, COLOR_COUNT do
            if score[c] < score[best] or (score[c] == score[best] and load[c] < load[best]) then best = c end
        end
        n.color = best
        load[best] = load[best] + n.count
        tick()
    end
    -- Now that all six slots have been allocated, move a voice only
    -- when doing so strictly reduces its weighted conflicts. Start with
    -- minor voices so frequent speakers keep their established colors.
    for i = #ranked, 1, -1 do
        local n = ranked[i]
        local cost = {}
        for neighbor, weight in pairs(conflicts[n] or {}) do
            local c = neighbor.color
            cost[c] = (cost[c] or 0) + weight
        end
        local best = n.color
        for c = 1, COLOR_COUNT do
            if (cost[c] or 0) < (cost[best] or 0) then best = c end
        end
        n.color = best
        tick()
    end
    -- Preserve the familiar first appearance order for actual palette IDs.
    local ids, next_id = {}, 0
    for _, n in ipairs(graph.order) do
        if not ids[n.color] then
            next_id = next_id + 1
            ids[n.color] = next_id
        end
        n.color = ids[n.color]
        graph.colors[n.name] = n.color
    end
end

local function learn(n, p)
    if p then
        n[p] = (n[p] or 0) + 1
    end
end

local function inferScenes(ranges, tick)
    -- Keep alias resolution and turn guessing local, even for a huge novel.
    local chunk = {}
    for i, r in ipairs(ranges) do
        chunk[#chunk + 1] = r
        local following = ranges[i + 1]
        if not following or following.paragraph > r.paragraph + 1
            or (#chunk >= 128 and following.paragraph ~= r.paragraph) then
            Speakers.infer(chunk)
            chunk = {}
        end
        tick()
    end
end

local function buildNodes(graph, ranges, votes, tick)
    -- Only join an abbreviated name when the whole book supplies exactly
    -- one expansion. Shared surnames remain separate.
    local aliases = {}
    for _, r in ipairs(ranges) do
        tick()
        local name = r.speaker
        if name and r.explicit and name:sub(1, 4) ~= "the " then
            local a, b = name:match("^(%S+) (%S+)$")
            if a then
                for _, key in ipairs({a, b}) do
                    if aliases[key] == nil then aliases[key] = name
                    elseif aliases[key] ~= name then aliases[key] = false end
                end
            end
        end
    end
    graph.aliases = aliases
    local recent = {}
    for i, r in ipairs(ranges) do
        if i > 1 and r.paragraph > ranges[i - 1].paragraph + 1 then recent = {} end
        if r.speaker then
            r.speaker = aliases[r.speaker] or r.speaker
            local n = node(graph, r.speaker)
            n.count = n.count + 1
            if r.explicit or r.subject then learn(n, r.cue or r.possessive or r.pronoun) end
            if r.explicit and (i == 1 or ranges[i - 1].paragraph ~= r.paragraph or ranges[i - 1].speaker ~= r.speaker) then
                for _, entry in ipairs(recent) do
                    if r.paragraph - entry.at <= 4 then connect(graph, n, entry.node) end
                end
                if #recent == 4 then table.remove(recent, 1) end
                recent[#recent + 1] = {at = r.paragraph, node = n}
            end
        end
        tick()
    end
    for key, counts in pairs(votes) do
        tick()
        local n = graph.nodes[aliases[key] or key]
        if n then
            for p, count in pairs(counts) do n[p] = (n[p] or 0) + count end
        end
    end
    -- One noisy attribution should not erase dozens of independent cues.
    for _, n in ipairs(graph.order) do
        tick()
        local total = (n.he or 0) + (n.she or 0) + (n.they or 0)
        for _, p in ipairs({"he","she","they"}) do
            if total >= 2 and (n[p] or 0) >= 0.9 * total then n.cue = p end
        end
        -- First-person tags exclude the narrator from third-person choices.
        if n.name == "@narrator" then n.cue = "I" end
    end
end

-- Look ahead within an uninterrupted exchange. Do not treat a missing
-- pronoun profile as evidence that a character cannot be speaking.
local function pairedSpeaker(graph, ranges, i, first, second, third)
    local r = ranges[i]
    local index = r.paragraph
    if not first or index - first.at > 5 or (third and index - third <= 5) then return end
    local a = first.node
    local b = second and index - second.at <= 5 and second.node
    if not b then
        local at = index
        for j = i + 1, math.min(i + 6, #ranges) do
            local next_turn = ranges[j]
            if next_turn.paragraph > at + 1 or next_turn.paragraph > index + 3 then break end
            at = next_turn.paragraph
            if next_turn.explicit and next_turn.speaker and next_turn.speaker ~= a.name then
                local candidate = graph.nodes[next_turn.speaker]
                if not candidate or (b and candidate ~= b) then return end
                b = candidate
            end
        end
    end
    if not b or (a.neighbors[b] or 0) < 2 then return end
    -- Local contradictions override even a strong book-wide majority.
    for _, n in ipairs({a, b}) do
        local local_cue = r.scene[n.name]
        if local_cue ~= nil and local_cue ~= n.cue then return end
    end
    if a.cue and b.cue and a.cue ~= b.cue then
        if a.cue == r.pronoun then return a.name end
        if b.cue == r.pronoun then return b.name end
    end
end

-- A title or family relationship may refer to different people elsewhere.
-- Scope it to this exchange and never train pronouns or turn order with it.
local function resolveRoles(graph, ranges, tick)
    local scene, counts
    for i, r in ipairs(ranges) do
        local previous = ranges[i - 1]
        if not previous or r.paragraph > previous.paragraph + 1 then
            scene, counts = i, {}
        end
        if r.role then
            local entry = counts[r.role]
            if not entry then
                entry = {name = r.role .. "#" .. scene, count = 0}
                counts[r.role] = entry
            end
            entry.count = entry.count + 1
            r.role_entry = entry
        elseif r.role_bridge and previous and previous.role == r.role_bridge
            and previous.paragraph == r.paragraph then
            r.role_entry = previous.role_entry
            -- A directly tagged split line establishes a local voice.
            if r.role_entry then r.role_entry.split = true end
        end
        tick()
    end
    for _, r in ipairs(ranges) do
        local entry = r.role_entry
        if not r.speaker and entry and (entry.count >= 2 or entry.split) then
            r.speaker = entry.name
            local n = node(graph, entry.name)
            n.count = n.count + 1
        end
        tick()
    end
end

local function resolveTurns(graph, ranges, tick)
    -- Additional matches may continue within a paragraph. Only explicit
    -- tags establish the recent speakers used for later turns.
    local first, second, third, prior
    for i, r in ipairs(ranges) do
        local index = r.paragraph
        if prior and index > prior.paragraph + 1 then first, second, third = nil, nil, nil end
        local name = r.speaker
        if not name and prior and prior.paragraph == index and prior.speaker
            and (r.continued or r.resume_pronoun or r.bridge) then
            local p = r.resume_pronoun or r.bridge or r.pronoun
            local n = graph.nodes[prior.speaker]
            if p and n.cue == p then name = prior.speaker end
        elseif not name and r.clean_start and r.pronoun and not r.ambiguous and not r.subject
            and not r.continued and prior and prior.paragraph < index then
            name = pairedSpeaker(graph, ranges, i, first, second, third)
        end
        -- An untagged reply between two turns by the same
        -- partner can complete an established two-voice exchange.
        local following = ranges[i + 1]
        if not name and r.bare and prior and following and first and second
            and (not third or index - third > 7) and index - second.at <= 7
            and prior.paragraph == index - 1 and ranges[i - 2].speaker == second.node.name
            and following.paragraph == index + 1 and following.explicit
            and prior.speaker == first.node.name and following.speaker == prior.speaker
            and (first.node.neighbors[second.node] or 0) >= 4 then
            if not r.address or second.node.name ~= r.address:lower() then name = second.node.name end
        end
        if r.explicit and name then
            local n = graph.nodes[name]
            if not first or first.node ~= n then
                if second and second.node ~= n then third = second.at end
                second = first
            end
            first = {node = n, at = index}
        end
        if name then graph.assigned = graph.assigned + 1 end
        prior = {r[1], r[2], speaker = name, paragraph = index}
        graph.ranges[i] = prior
        tick()
    end
end

-- Only use names already seen as speakers. Shared short forms are unsafe.
local function known(graph, word)
    if not word then return end
    local key = word:lower()
    if graph.aliases[key] == false then return end
    local n = graph.nodes[graph.aliases[key] or key]
    if n and n.count >= 3 then return n end
end

local function cleanLink(graph, r, prior)
    if not r.join or not prior or not r.ends then return end
    if r.continued and r.pronoun and graph.nodes[prior].cue == r.pronoun then return prior end
    if not r.continued and not r.aside then
        local cue = r.next_cue and r.next_cue:lower()
        if not cue or r.recipient or graph.nodes[prior].cue ~= cue then return end
    end
    local lead = known(graph, r.lead)
    if lead and lead.name ~= prior then return end
    if r.lead == "I" and prior ~= "@narrator" then return end
    local p = r.pronoun or r.bridge or r.resume_pronoun
    if p and graph.nodes[prior].cue ~= p then return end
    return prior
end

-- Freeze the evidence before refining any turns. A new match can continue
-- within its paragraph, but cannot train the next paragraph.
local function nearby(turns, leads, at, p, scene)
    local scores = {}
    for _, dir in ipairs({-1, 1}) do
        for d = 1, 10 do
            local pos = at + dir * d
            if leads[pos] == false then break end
            local n = turns[pos] or leads[pos]
            -- A single immediately adjacent turn often belongs to a
            -- different speaker. Prefer a matching turn two lines away.
            if n and n.count >= 4 and n.cue == p and (scene[n.name] == nil or scene[n.name] == p) then
                local weight = turns[pos] and (d == 1 and 2 or 12 / d) or 9 / d
                scores[n] = (scores[n] or 0) + weight
            end
        end
    end
    local first, best, other = nil, 0, 0
    for n, score in pairs(scores) do
        if score > best then
            first, best, other = n, score, best
        elseif score > other then other = score end
    end
    if best >= 3 and best > other * 2 then return first.name end
end

-- Infer the phase of a two-person exchange from the nearest tagged turns.
local function alternating(turns, rows, at)
    local pair = {}
    local nearest = 9
    for _, dir in ipairs({-1, 1}) do
        for d = 1, 8 do
            local pos = at + dir * d
            if not rows[pos] then break end
            local n = turns[pos]
            if n then
                local slot = d % 2
                if (pair[slot] and pair[slot] ~= n) or pair[1 - slot] == n then
                    if d <= 2 then return end
                    break
                end
                pair[slot] = n
                nearest = math.min(nearest, d)
            end
        end
    end
    local a, b = pair[0], pair[1]
    if a and b and a.count >= 4 and b.count >= 4 and (a.neighbors[b] or 0) >= 2
        and nearest <= 2 then return a.name end
end

local function refine(graph, ranges, leads, tick)
    local turns, rows = {}, {}
    for pos, word in pairs(leads) do
        if word then leads[pos] = known(graph, word) end
        tick()
    end
    for i, r in ipairs(ranges) do
        local at = r.paragraph
        local n = graph.nodes[graph.ranges[i].speaker]
        if n then
            if turns[at] and turns[at] ~= n then rows[at] = false end
            turns[at] = n
        end
        if rows[at] == nil then rows[at] = true end
        tick()
    end
    for i, r in ipairs(ranges) do
        local at, entry = r.paragraph, graph.ranges[i]
        local name = entry.speaker
        if not name and not r.ambiguous and not r.subject and not r.role and not r.role_bridge then
            if r.later then
                name = cleanLink(graph, r, graph.ranges[i - 1].speaker)
            end
            local actor = known(graph, r.lead)
            local p = r.pronoun
            if not p and r.lead then
                local key = r.lead:lower()
                if key == "he" or key == "she" or key == "they" then p = key end
            end
            if not name and not r.later and not r.blocked and actor and ((not p and r.ends) or p and actor.cue == p) then
                name = actor.name
            end
            if not name and p and not r.continued and not r.later and not actor and not r.blocked then
                name = nearby(turns, leads, at, p, r.scene)
            end
            if not name and r.bare then
                name = alternating(turns, rows, at)
            end
            if name and r.address and known(graph, r.address) == graph.nodes[name] then name = nil end
            if name then
                entry.speaker = name
                graph.assigned = graph.assigned + 1
            end
        end
        tick()
    end
end

function Graph.build(ranges, votes, tick, leads, context)
    local graph = {ranges = {}, nodes = {}, order = {}, colors = {}, edges = 0, assigned = 0}
    inferScenes(ranges, tick)
    buildNodes(graph, ranges, votes, tick)
    resolveRoles(graph, ranges, tick)
    resolveTurns(graph, ranges, tick)
    refine(graph, ranges, leads, tick)
    require("dialoghighlight_scenes").apply(graph, ranges, context, tick)
    graph.aliases = nil
    palette(graph, tick)
    return graph
end

-- Binary search ordered, non-overlapping quote endpoints. No layout-dependent
-- line boxes are stored in the book index.
function Graph.firstRange(graph, doc, start)
    local ranges = graph.ranges
    local lo, hi = 1, #ranges + 1
    while lo < hi do
        local mid = math.floor((lo + hi)/2)
        if doc:compareXPointers(ranges[mid][2], start) >= 0 then
            lo = mid + 1
        else
            hi = mid
        end
    end
    return lo
end

return Graph
