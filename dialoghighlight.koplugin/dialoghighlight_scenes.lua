-- Temporary evidence for the book scan. No paragraph text or scoring tables
-- are needed after the index has been built.
local Scenes = {}
local function set(list)
    local result = {}
    for word in list:gmatch("%S+") do result[word] = true end
    return result
end
local actions = set([[
    turned nodded smiled glanced shook looked leaned laughed grinned paused
    stood shrugged lifted pointed raised lowered sighed blinked stared frowned
    said asked whispered replied spoke stepped took opened closed drew folded
    turn nod smile glance shake look lean laugh grin pause stand shrug lift
    point raise lower sigh blink stare frown say ask whisper reply step take
    open close draw fold watch watched rub rubbed gesture gestured
    reach reached grab grabbed meet met wheel wheeled touch touched drop dropped
    stare laugh sigh step pull pulled wave waved set put sit sat lean start started
    push pushed tap tapped lift place placed move moved blink breathe breathed
    notice noticed study studied face faced grin try tried wonder wondered feel felt
    know knew think thought want wanted need needed
]])
local leaving = set("left departed exited vanished withdrew")
local kin = set("father mother sister brother daughter son husband wife")
local pronouns = set("he she they")

local function identity(graph, word)
    if not word then return end
    local key = word:lower()
    if graph.aliases[key] == false then return end
    return graph.nodes[graph.aliases[key] or key]
end

local function bind(map, key, value)
    if map[key] == nil then map[key] = value
    elseif map[key] ~= value then map[key] = false end
end

-- Extract only narration. The same name inside a quotation may be a
-- listener, a reference to someone absent, or part of a story.
local function voiceHint(text)
    local p = text:match("^%s*%u%l+%s+%l+[^.!?]-%s(h%l+)%s+%l")
    if p == "his" then return "he" end
    if p == "her" then return "she" end
    p = text:match("^%s*%u%l+%s+%l+[^.!?]*%.%s+(%u%l+)%s+%l")
    if p == "He" or p == "She" then return p:lower() end
end

function Scenes.observe(text, context, pos, path)
    local heading = path:match("/h[1-6]%[") or path:match("/h[1-6]$") or
        text:match("^%s*[Cc]hapter%s+") or text:match("^%s*[%*#~]") or text:match("^%s*%d+%s*$")
    -- A leading quotation leaves no introductory prose to analyze.
    if text:sub(1, 3) == "“" or text:sub(1, 3) == "‘" or text:sub(1, 1) == '"' then
        context[pos] = {boundary = heading ~= nil}
        return
    end
    local prose = text:gsub("’", "'"):gsub("“.*", ""):gsub("‘.*", ""):gsub('".*', "")
    local subject, verb = prose:match("^%s*(%u[%a'%-]*)%s+(%l+)")
    local name, role = prose:match("^%s*(%u%l+), the (%l+),")
    local owner, family, relative = prose:match("^%s*(%u%l+)'s (%l+), (%u%l+),")
    local hint = prose:match("^%s*%u[%a'%-]+%s+%l+%.%s+(%u%l+)%s+%l")
    local viewpoint = prose:match("^%s*My name is (%u%l+)[%.!,]")
    local title = prose:match("^%s*The%s+(%u%l+)%s+%l")
    context[pos] = {
        opening = prose:match("^%s*(%u%l+)%s+"),
        title = title and "the " .. title:lower(),
        voice_hint = voiceHint(prose),
        boundary = heading ~= nil, subject = subject, verb = verb, -- Leaving a place does not necessarily end a conversation.
        departing = leaving[verb] and prose:match("^%s*%u[%a'%-]*%s+%l+%.%s*$") ~= nil,
        hint = hint and hint:lower(), first = subject == "I" and actions[verb], viewpoint = viewpoint,
        name = name, role = role, owner = owner, family = family, relative = relative,
    }
end

local function prepare(graph, ranges, context, tick)
    local scenes, scene, hints = {}, nil, {}
    for pos, beat in ipairs(context) do
        if not scene or beat.boundary then
            scene = {aliases = {}, first = 0}
        end
        scenes[pos] = scene
        if beat.first then scene.first = scene.first + 1 end
        if beat.viewpoint then bind(scene, "view", beat.viewpoint:lower()) end
        if beat.role and identity(graph, beat.name) then bind(scene.aliases, "the " .. beat.role, beat.name:lower()) end
        if kin[beat.family] then
            local owner = identity(graph, beat.owner)
            local possessive = owner and ({he = "his", she = "her", they = "their"})[owner.cue]
            if possessive then bind(scene.aliases, possessive .. " " .. beat.family, beat.relative:lower()) end
        end
        beat.node = identity(graph, beat.subject)
        if beat.node and pronouns[beat.hint] and actions[beat.verb] then
            local evidence = hints[beat.node] or {}
            evidence[beat.hint] = (evidence[beat.hint] or 0) + 1
            hints[beat.node] = evidence
        end

        tick()
    end
    for _, r in ipairs(ranges) do
        local scene = scenes[r.paragraph]
        if r.explicit then context[r.paragraph].speaker = graph.nodes[r.speaker] end
        if r.speaker == "@narrator" and r.explicit then scene.first = scene.first + 1 end
        tick()
    end
    -- Supplemental evidence only fills gaps. Require independent
    -- agreement and never overwrite an established association.
    for n, counts in pairs(hints) do
        local key, count = next(counts)
        if not n.cue and not next(counts, key) and count + (n[key] or 0) >= 2
            and (n.he or 0) + (n.she or 0) + (n.they or 0) == (n[key] or 0) then n.cue = key end
    end
    return scenes
end

local function infer(graph, ranges, context, scenes, i)
    local r = ranges[i]
    local pos = r.paragraph
    local scene, entry = scenes[pos], graph.ranges[i]
    local role = r.role or r.role_bridge
    local alias = scene.aliases[role or entry.speaker]
    if alias then return alias end
    if entry.speaker == "@narrator" then return scene.view or nil end
    if entry.speaker or r.ambiguous or r.subject or role then return end
    local beat = context[pos]
    if not r.later and not r.blocked and r.ends and beat.first and scene.first >= 3
        and not r.pronoun then return scene.view or "@narrator" end
    if scene.first >= 3 and not r.pronoun and r.narrates then return scene.view or "@narrator" end
    if r.later and r.join and r.ends and not r.recipient then
        local prior = graph.ranges[i - 1].speaker
        local n = graph.nodes[prior]
        if n and n.count >= 4 and r.solo and not r.pronoun
            and (not r.next_cue or n.cue == r.next_cue:lower()) then return prior end
        if n and (r.continued or r.bridge or r.resume_pronoun)
            and n.cue and n.cue == (r.pronoun or r.bridge or r.resume_pronoun) then return prior end
    end
    if r.later then return end
    if r.action and r.ends and not r.pronoun and not r.competing then
        local n = identity(graph, r.action)
        if n and n.count >= 4 and not r.address then return n.name end
    end
    local p = r.pronoun or (r.lead and r.lead:lower())
    if not pronouns[p] then return end
    if r.action and r.pronoun then
        local actor = identity(graph, r.action)
        if actor and actor.cue == p then return actor.name end
    end
    if r.blocked then return end
    local match, score = nil, 0
    for _, dir in ipairs({-1, 1}) do
        local excluded = {}
        for d = 1, 14 do
            local at = pos + dir * d
            if scenes[at] ~= scene then break end
            local b = context[at]
            local n = b.node or b.speaker
            if b.departing and n and dir < 0 then excluded[n] = true end
            if n and n.count >= 4 and n.cue == p and not excluded[n] then
                if match and match ~= n then return end
                match = n
                score = score + (d <= 5 and 2 or 1)
            end
        end
    end
    if match and score >= 2 and (r.scene[match.name] == nil or r.scene[match.name] == p) then
        return match.name
    end
end

-- Max-sum dynamic programming. Each direction computes the best sequence
-- ending in each voice, including the option of leaving a line unknown.
local function sweep(rows, start, stop, step, tick)
    local scores = {}
    for i = start, stop, step do
        local row, previous = rows[i], scores[i - step]
        local current = {}
        for name, weight in pairs(row) do
            local best = 0
            if previous then
                best = -math.huge
                for prev, value in pairs(previous) do
                    local change = (name == "?" or prev == "?") and 0 or (prev == name and -2 or 2)
                    best = math.max(best, value + change)
                end
            end
            current[name] = weight + best
        end
        scores[i] = current
        tick()
    end
    return scores
end

local function optimize(graph, ranges, entries, lo, hi, tick)
    if hi - lo < 2 then return end
    -- Skip complete stretches and stop as soon as a third voice appears.
    local a, b, missing
    for i = lo, hi do
        local name = entries[i].speaker
        if not name then missing = true
        elseif not a then a = name
        elseif name ~= a then
            if b and b ~= name then return end
            b = name
        end
    end
    if not missing or not b then return end
    local na, nb = graph.nodes[a], graph.nodes[b]
    if not na or not nb or (na.neighbors[nb] or 0) < 3 then return end
    local rows, cast = {}, {na, nb}
    for i = lo, hi do
        local r, name = ranges[i], entries[i].speaker
        local row = {[name or "?"] = 0}
        if not name and (r.bare or (r.clean_start and r.pronoun and not r.ambiguous and not r.subject
            and na.cue and nb.cue and na.cue ~= nb.cue)) then
            for _, n in ipairs(cast) do
                if identity(graph, r.address) ~= n and (not r.pronoun or n.cue == r.pronoun) then
                    row[n.name] = r.pronoun and 2 or -1
                end
            end
        end
        rows[i] = row
    end
    local forward = sweep(rows, lo, hi, 1, tick)
    local backward = sweep(rows, hi, lo, -1, tick)
    for i = lo, hi do
        local row = rows[i]
        if row["?"] then
            local winner, best, second = nil, -math.huge, -math.huge
            for key, weight in pairs(row) do
                local total = forward[i][key] + backward[i][key] - weight
                if total > best then winner, best, second = key, total, best
                elseif total > second then second = total end
            end
            if winner ~= "?" and best - second >= 1 then entries[i].speaker = winner end
        end
    end
end

-- A first-person narrator cannot be the referent of a third-person tag.
-- Keep these extra cues local to the scan, separate from the general graph.
local gestures = set([[
    nod smile shake laugh grin shrug pause lean point raise lower sigh blink stare
    frown rub gesture wave turn glance look step spit roll wrinkle arch tilt
    chuckle snort smirk sneer wince scowl growl bark cry shout yell scream call
    snap whisper hiss mutter reply answer say ask add protest demand warn interrupt
    continue repeat explain lie offer admit insist tell murmur hold lift grab
    reach press tap pull touch clench fold spread draw push boom croon grunt rasp
    rumble snarl purr giggle croak howl roar drawl tease declare remind speak
    stifle shift squint set kiss advise retort order begin finish assure remark
    echo agree suggest muse announce bellow chide command salute bare wink flash
    bow clap cock choke blurt drone correct scoff cut sing holler complain shriek
    tug toss wipe pat run bend straighten brush scratch sit stand narrow open
    close grip examine force breathe
]])
-- Precompute the same suffix matches once instead of stripping endings
-- for every action in a book.
local inflected = {}
for verb in pairs(gestures) do
    inflected[verb .. "s"], inflected[verb .. "es"] = true, true
end
for verb in pairs(inflected) do gestures[verb] = true end


local function hasNarrator(narrator, total)
    return narrator and narrator.count >= 5 and narrator.count * 10 >= total
end

local function register(graph, name, count)
    local n = {name = name, neighbors = {}, count = count, first = #graph.order + 1}
    graph.nodes[name], graph.order[n.first] = n, n
    return n
end

local function viewpoint(graph, ranges, context, scenes, turns, tick)
    local narrator = graph.nodes["@narrator"]
    local first_person = hasNarrator(narrator, #ranges)
    local votes, cues, titles = {}, {}, {}
    local function vote(n, p)
        if not n or n.cue or not p then return end
        local v = votes[n] or {he = 0, she = 0}
        v[p] = v[p] + 1
        votes[n] = v
    end
    for _, beat in ipairs(context) do
        vote(beat.node, beat.voice_hint)
        tick()
    end
    for _, r in ipairs(ranges) do
        if r.hint then vote(identity(graph, r.actor), r.hint) end
        if r.role and r.title == r.role then titles[r.role] = (titles[r.role] or 0) + 1 end
        tick()
    end
    for n, v in pairs(votes) do
        if v.he >= 2 and v.he >= 4 * v.she then cues[n] = "he" end
        if v.she >= 2 and v.she >= 4 * v.he then cues[n] = "she" end
    end
    -- Search farther back than forward. Never use an inferred pronoun
    -- as evidence for resolving the next one.
    if not first_person then return cues end
    local function partner(pos, p)
        local match
        for at = math.max(1, pos - 15), math.min(#context, pos + 8) do
            local beat = context[at]
            local n = beat.anchor or beat.node
            if scenes[at] == scenes[pos] and n and (n.cue or cues[n]) == p then
                if beat.departing or (match and match ~= n) then return end
                match = n
            end
        end
        return match
    end
    -- Capitalized titles can recur even when the local role detector
    -- sees only one tag per exchange.
    local function titled(r)
        if (titles[r.title] or 0) < 3 then return end
        local name = r.title
        if not graph.nodes[name] then register(graph, name, 0) end
        return name
    end
    for _, turn in ipairs(turns) do
        local pos = turn.pos
        local scene, beat = scenes[pos], context[pos]
        turn.name = graph.ranges[turn.index].speaker
        if scene.first >= 3 and not turn.mixed then
            local r = ranges[turn.start]
            local subject, verb = r.actor, r.verb
            if not subject and not r.title and not r.blocked then subject, verb = beat.subject, beat.verb end
            if not turn.name and not r.ambiguous and not r.subject then
                if r.title and (r.role or gestures[verb]) then turn.name = titled(r)
                elseif not r.role and r.pronoun then turn.p = r.pronoun
                elseif r.expression then turn.p = r.expression
                elseif not r.role and gestures[verb] and subject then
                    local key = subject:lower()
                    if pronouns[key] then turn.p = key
                    elseif subject == "I" then turn.name = scene.view or narrator.name
                    else
                        local n = identity(graph, subject)
                        if n and n.count >= 2 then turn.name = n.name end
                    end
                end
            end
            if r.address and identity(graph, r.address) == graph.nodes[turn.name] then turn.name = nil end
            beat.anchor = graph.nodes[turn.name]
        end
        tick()
    end
    for _, turn in ipairs(turns) do
        local pos = turn.pos
        if scenes[pos].first >= 3 and not turn.mixed then
            local n = graph.nodes[turn.name] or (turn.p and partner(pos, turn.p))
            if n and identity(graph, ranges[turn.start].address) ~= n then
                for j = turn.start, turn.last do
                    tick()
                    local r = ranges[j]
                    local lead = r.later and r.lead
                    local actor = identity(graph, lead)
                    local p = lead and lead:lower()
                    local agrees = (not actor or actor == n)
                        and (not pronouns[p] or (n.cue or cues[n]) == p)
                    if agrees and not graph.ranges[j].speaker and (not r.role or r.role == n.name)
                        and not r.ambiguous and not r.subject
                        and (not r.pronoun or r.pronoun == (n.cue or cues[n]))
                        and (not r.later or (r.join and (not r.competing or r.single_actor)))
                        and identity(graph, r.address) ~= n then
                        graph.ranges[j].speaker = n.name
                    end
                end
            end
        end
        tick()
    end
    return cues
end

-- Freeze each paragraph's evidence before resolving replies. A predicted
-- pronoun or untagged reply must never become another paragraph's anchor.
local occupations = set([[
    lieutenant smuggler watcher courier banker ambassador lady fellow soldier man woman
    pilot guard officer colonel captain general doctor servant governor sergeant
    messenger priest boy girl child
]])

local function refineTurns(graph, ranges, context, scenes, turns, cues, tick)
    local function cue(n)
        return n and (n.cue or cues[n])
    end
    local function speaker(word)
        local n = identity(graph, word)
        if n and (n.count >= 3 or (n.count >= 1 and word:match("^the "))) then return n end
    end
    local narrator = graph.nodes["@narrator"]
    local first_person = hasNarrator(narrator, #ranges)
    -- Prefer explicit evidence, then an action or a speech introduction.
    -- Do not let a later, weaker rule replace a successful match.
    local function anchor(t, r, beat, word)
        local known = graph.nodes[graph.ranges[t.start].speaker]
        if known or t.mixed or r.ambiguous then return known end
        local listener = identity(graph, r.address)
        local scene = scenes[t.pos]
        local viewpoint = first_person and scene.first >= 3 and graph.nodes[scene.view or narrator.name]
        if not r.subject and not t.p then
            local action = r.clean_start and r.verb and r.verb:match("^[a-z]+[ds]$")
            if not r.blocked and (r.inverted or action or (beat.title and not r.actor)) then
                local actor = speaker(word)
                if actor and actor ~= listener then return actor end
            end
            if viewpoint and r.clean_start and r.actor == "I" and r.verb
                and r.verb ~= "hear" and r.verb ~= "listen" and r.verb ~= "watch" then
                return viewpoint
            end
        end
        if not r.blocked or r.colon then
            local actor = speaker(r.subject or r.last_actor or r.intro)
            if actor and actor ~= listener and (not t.p or cue(actor) == t.p) then return actor end
            if not t.p and not r.actor and (r.ends or r.colon) then
                local n = speaker(beat.title or beat.subject or beat.opening)
                if n and n ~= listener then return n end
            end
        end
        if r.actor or not r.ends then return end
        local n = speaker(beat.title or beat.subject)
        if not r.subject and not r.shift and not r.competing then
            if viewpoint and (beat.subject or beat.opening) == "I" then return viewpoint end
            if r.full_stop then return n end
        end
        if not t.p and r.full_stop and pronouns[r.shift] and cue(n) == r.shift then return n end
    end

    for _, t in ipairs(turns) do
        local r, beat = ranges[t.start], context[t.pos]
        local inverted = r.inverted and "the " .. r.inverted:lower()
        local word = inverted or r.title or r.actor or beat.title or r.intro or r.lead or beat.opening
        if r.colon and not r.actor and (r.intro == "he" or r.intro == "she") then word = r.intro end
        local key = word and word:lower()
        t.p = r.pronoun or r.expression or (pronouns[key] and key)
        t.anchor = anchor(t, r, beat, word)
        if t.anchor and t.anchor.count >= 4 then scenes[t.pos].has_cast = true end
        if not t.mixed then beat.voice = t.anchor or speaker(beat.title) end
        tick()
    end

    -- A neighboring speaker often asks the question. Favor the speaker
    -- two turns back and require a margin over competing matches.
    local function resolve(t)
        local pos, p = t.pos, t.p
        local listener = identity(graph, ranges[t.start].address)
        local scores, adjacent = {}, {}
        for at = math.max(1, pos - 15), math.min(#context, pos + 9) do
            local b = context[at]
            local d = math.abs(at - pos)
            if scenes[at] == scenes[pos] then
                local n = b.voice or b.node or speaker(b.title) or speaker(b.opening)
                if n and n.count >= 4 and cue(n) == p and listener ~= n then
                    if b.departing and at < pos then scores[n] = -1000
                    elseif not b.departing then
                        local weight = d <= 2 and 6 or d <= 4 and 4 or 2
                        if at < pos then weight = weight + 1 end
                        if d == 1 and b.voice then
                            adjacent[n] = true
                            weight = 0
                        end
                        if d == 2 and b.voice then weight = weight + 3 end
                        scores[n] = (scores[n] or 0) + weight
                    end
                end
            end
        end
        local best, first, second = nil, 0, 0
        for n, score in pairs(scores) do
            if score > first then best, second, first = n, first, score
            elseif score > second then second = score end
        end
        if not best or (adjacent[best] and ranges[t.start].pronoun) then return end
        if ranges[t.start].pronoun and second > 0 and first < 3 * second then return end
        if first >= 8 and first >= second * 2 and first - second >= 6 then return best end
        if first >= 4 and second == 0 and best.count >= 8 then return best end
    end

    -- Resolve all pronouns before scoring untagged answers.
    for _, t in ipairs(turns) do
        local r = ranges[t.start]
        if t.p and not t.anchor and not r.ambiguous and not r.subject and not r.role
            and not t.mixed and (not r.blocked or r.colon or (r.full_stop and not r.shift and not r.competing)) then
            t.resolved = resolve(t)
        end
        tick()
    end

    local function answer(i, t)
        local a, b = turns[i - 1], turns[i + 1]
        local pos, scene = t.pos, scenes[t.pos]
        if not a or not b or a.pos ~= pos - 1 or b.pos ~= pos + 1 or a.mixed or b.mixed
            or scenes[a.pos] ~= scene or scenes[b.pos] ~= scene then return end
        local other = a.anchor
        if not other or other ~= b.anchor then return end
        local match
        for j = math.max(1, i - 5), math.min(#turns, i + 5) do
            local row = turns[j]
            if math.abs(row.pos - pos) <= 7 and scenes[row.pos] == scene then
                local n = row.anchor or row.resolved
                if row.mixed then return end
                if n and n ~= other then
                    if match and match ~= n then return end
                    match = n
                end
            end
        end
        if match and match.count >= 4 and other.count >= 4 and a.pos > 1
            and (context[a.pos - 1].voice == match or (context[b.pos + 1] and context[b.pos + 1].voice == match))
            and (match.neighbors[other] or 0) >= 3 then return match end
    end

    -- With a well-established first-person voice, one other participant
    -- may account for most of a scene. Require local evidence too.
    local function dialogue(i, t)
        local pos, scene = t.pos, scenes[t.pos]
        if not first_person or scene.first < 3 then return end
        local view = graph.nodes[scene.view or narrator.name]
        if not view then return end
        local partner, narrator_turns, partner_turns, balance = nil, 0, 0, 0
        for _, dir in ipairs({-1, 1}) do
            for d = 1, 7 do
                local row = turns[i + d * dir]
                if not row or row.mixed or scenes[row.pos] ~= scene or math.abs(row.pos - pos) > d + 2 then break end
                local n = row.anchor or row.resolved
                if n then
                    if n ~= view then
                        if partner and partner ~= n then return end
                        partner = n
                        partner_turns = partner_turns + 1
                    else
                        narrator_turns = narrator_turns + 1
                    end
                    if math.abs(row.pos - pos) == d then
                        local score = d == 1 and 5 or d == 2 and 3 or 1
                        balance = balance + (((d % 2 == 0) == (n == view)) and score or -score)
                    end
                end
            end
        end
        if not partner or partner.count < 4 then return end
        if t.p then
            if narrator_turns >= 1 and partner_turns >= 2 and cue(partner) == t.p then return partner end
        elseif narrator_turns >= 1 and partner_turns >= 1 and narrator_turns + partner_turns >= 3 and math.abs(balance) >= 5 then
            return balance > 0 and view or partner
        end
    end

    for i, t in ipairs(turns) do
        local r = ranges[t.start]
        local safe = not r.blocked or r.colon or t.anchor or (r.full_stop and not r.shift and not r.competing)
        if safe and not t.mixed and not r.ambiguous and (not r.subject or t.anchor) then
            local n = t.anchor or t.resolved
            if not n and r.bare and r.ends then n = answer(i, t) or dialogue(i, t) end
            if not n and t.p and not r.role then n = dialogue(i, t) end
            if not n and r.direct_role and not r.later and not t.p and scenes[t.pos].has_cast then
                local role = "the " .. r.direct_role:lower()
                if r.role or occupations[r.direct_role] or speaker(role) then
                    n = speaker(role)
                    if not n then
                        n = register(graph, role .. "#" .. t.start, 1)
                    end
                end
            end

            if n and identity(graph, r.address) ~= n and (not t.p or cue(n) == t.p) then
                for j = t.start, t.last do
                    local line = ranges[j]
                    local lead = line.lead and line.lead:lower()
                    local actor = speaker(lead)
                    local p = line.pronoun or (pronouns[lead] and lead)
                    if line.later and line.shift then
                        local next_actor = speaker(line.shift)
                        if (next_actor and next_actor ~= n) or (pronouns[line.shift] and cue(n) ~= line.shift) then break end
                    end
                    local delivery = line.delivery and line.delivery:lower()
                    local linked = line.flow or line.continued
                        or (line.colon and ((p and p == cue(n)) or speaker(line.intro) == n
                            or (delivery and delivery == cue(n))))
                        or (line.full_stop and line.ends and (line.shift == cue(n) and line.shift or (not line.shift and not line.competing)))
                    if line.later and (n.count < 3 or not linked or (line.recipient and line.next_cue)
                        or (actor and actor ~= n) or (lead == "i" and cue(n) ~= "I")) then break end
                    if (line.role and n.name:match("^[^#]+") ~= line.role)
                        or (line.subject and speaker(line.subject) ~= n) or line.ambiguous or (p and cue(n) ~= p)
                        or identity(graph, line.address) == n then break end
                    if not graph.ranges[j].speaker then graph.ranges[j].speaker = n.name end
                    tick()
                end
            end
        end
        tick()
    end
end

-- A direct address can name the answering speaker. The markers are
-- collected from the source, independently of the previous guesses.
local function recoverExchange(graph, ranges, scenes, cues, index)
    local r = ranges[index]
    local pos = r.paragraph
    local prev, following = ranges[index - 1], ranges[index + 1]
    local function cue(node)
        return node and (node.cue or cues[node])
    end
    local p = r.tag_pronoun
    if not p and not (r.bare and r.ends) then return end
    if p and (r.blocked or r.subject or r.continued or not r.clean_start
        or (prev and prev.paragraph == pos)) then return end
    local listener = identity(graph, r.address or r.trailing_address)
    local function nearby(other)
        return other and math.abs(other.paragraph - pos) == 1
            and scenes[other.paragraph] == scenes[pos]
    end
    local function taggedSpeaker(other)
        return nearby(other) and graph.nodes[other.speaker]
    end
    local left, right = taggedSpeaker(prev), taggedSpeaker(following)
    if listener then
        -- Reciprocal address with a confirmed speaker on the other turn.
        for _, other in ipairs({prev or false, following or false}) do
            if taggedSpeaker(other) == listener then
                local match = identity(graph, other.address or other.trailing_address)
                if match and match ~= listener and (not p or cue(match) == p)
                    and (not left or left == listener) and (not right or right == listener) then
                    return match
                end
            end
        end
    end
    -- Consecutive turns can contain a question and an answer even
    -- when the addressee is named only in the question.
    if not p and prev and left and prev.question then
        local match = identity(graph, prev.address or prev.trailing_address)
        if match and match.seen_before_recovery and match ~= left and match ~= listener
            and (not right or right == left or right == match) and (match.neighbors[left] or 0) >= 2 then return match end
    end
    if not p then return end
    -- When a named speaker addresses a character in the preceding or
    -- following turn, a matching pronoun can corroborate the addressee.
    for _, other in ipairs({prev or false, following or false}) do
        local speaker = taggedSpeaker(other)
        if speaker and cue(speaker) and cue(speaker) ~= p
            and (not left or left == speaker) and (not right or right == speaker) then
            local match = identity(graph, other.address or other.trailing_address)
            if match and match ~= speaker and match ~= listener and cue(match) == p
                and (match.neighbors[speaker] or 0) >= 2 then return match end
        end
    end
end

-- Use a wider window only for uninterrupted dialogue. Find the two named
-- voices first, then check the proposed order against the rest of the window.
-- The pass runs during indexing and only fills unresolved standalone lines.
local function recoverLongExchanges(graph, ranges, turns, scenes, tick)
    local entries = graph.ranges
    local max_distance = 16
    local min_surrounding_turns = 8

    for _, turn in ipairs(turns) do
        for j = turn.start, turn.last do
            local r = ranges[j]
            local name = entries[j].speaker
            if name and turn.established and turn.established ~= name then turn.mixed = true end
            turn.established = name or turn.established
            if r.explicit then
                if turn.explicit and turn.explicit ~= r.speaker then turn.mixed = true end
                turn.explicit = r.speaker
            end
        end
        local first, last = ranges[turn.start], ranges[turn.last]
        turn.listener = identity(graph, last.address or last.trailing_address)
        turn.pronoun = first.tag_pronoun or first.pronoun
        turn.trackable = not turn.mixed and (turn.explicit or turn.established or first.bare or turn.pronoun)
        tick()
    end

    local function candidate(i, turn)
        local scene = scenes[turn.pos]
        local same, opposite
        local function extend(step)
            local at, anchors = i, 0
            for offset = 1, max_distance do
                local j = i + offset * step
                local neighbor = turns[j]
                if not neighbor or not neighbor.trackable or neighbor.pos ~= turn.pos + offset * step
                    or scenes[neighbor.pos] ~= scene then break end
                local name = neighbor.explicit
                if name then
                    if offset % 2 == 0 then
                        if (same and same ~= name) or opposite == name then break end
                        same = name
                    else
                        if (opposite and opposite ~= name) or same == name then break end
                        opposite = name
                    end
                    anchors = anchors + 1
                end
                at = j
            end
            return at, anchors
        end

        local first, left = extend(-1)
        local last, right = extend(1)
        if not same or not opposite or left == 0 or right == 0 or last - first < min_surrounding_turns then return end
        local a, b = graph.nodes[same], graph.nodes[opposite]
        if not a or not b or not a.neighbors[b] or turn.listener == a then return end
        for j = first, last do
            if j ~= i then
                local neighbor = turns[j]
                local speaker, listener = a, b
                if (j - i) % 2 ~= 0 then speaker, listener = b, a end
                if (neighbor.established and neighbor.established ~= speaker.name)
                    or (neighbor.pronoun and speaker.cue and speaker.cue ~= neighbor.pronoun)
                    or (neighbor.listener and neighbor.listener ~= listener) then return end
            end
        end
        return a.name
    end

    for i, turn in ipairs(turns) do
        local r = ranges[turn.start]
        if not entries[turn.start].speaker and r.bare and r.ends then
            entries[turn.start].speaker = candidate(i, turn)
        end
        tick()
    end
end

function Scenes.apply(graph, ranges, context, tick)
    local scenes = prepare(graph, ranges, context, tick)
    for i, r in ipairs(ranges) do
        local entry = graph.ranges[i]
        local name = infer(graph, ranges, context, scenes, i)
        if name and (not r.address or name ~= r.address:lower()) then
            local n = identity(graph, name) or register(graph, name, 1)
            entry.speaker = n.name
        end
        tick()
    end
    -- Treat split quotations as one turn. A paragraph with conflicting
    -- names cannot be used to establish the order of an exchange.
    local turns = {}
    for i, r in ipairs(ranges) do
        local turn = turns[#turns]
        local name = graph.ranges[i].speaker
        if not turn or turn.pos ~= r.paragraph then
            turn = {start = i, pos = r.paragraph, index = i}
            turns[#turns + 1] = turn
        end
        tick()
        if name then
            if turn.name and turn.name ~= name then turn.mixed = true end
            turn.name, turn.index = name, i
        end
    end
    local sequence, entries, lo = {}, {}, 1
    for i, turn in ipairs(turns) do
        turn.last = turns[i + 1] and turns[i + 1].start - 1 or #ranges
        sequence[i], entries[i] = ranges[turn.index], graph.ranges[turn.index]
    end
    for i, turn in ipairs(turns) do
        local r = sequence[i]
        local following = sequence[i + 1]
        if turn.mixed or not following or following.paragraph ~= r.paragraph + 1 or i - lo >= 15
            or scenes[r.paragraph] ~= scenes[following.paragraph] then
            optimize(graph, sequence, entries, lo, turn.mixed and i - 1 or i, tick)
            lo = i + 1
        end
        tick()
    end
    -- Revisit short two-person exchanges within a longer conversation.
    for i, turn in ipairs(turns) do
        if not turn.name and not entries[i].speaker and not turn.mixed then
            local first, last = i, i
            for j = i - 1, math.max(1, i - 4), -1 do
                if scenes[turns[j].pos] ~= scenes[turn.pos] or turns[j].mixed or turns[j].pos ~= turns[j + 1].pos - 1 then break end
                first = j
            end
            for j = i + 1, math.min(#turns, i + 4) do
                if scenes[turns[j].pos] ~= scenes[turn.pos] or turns[j].mixed or turns[j].pos ~= turns[j - 1].pos + 1 then break end
                last = j
            end
            if first < i and last > i then optimize(graph, sequence, entries, first, last, tick) end
        end
        tick()
    end
    for i, r in ipairs(ranges) do
        local entry = graph.ranges[i]
        if not entry.speaker and r.later and r.join and r.ends and not r.recipient and not r.role then
            local prior = graph.ranges[i - 1].speaker
            local n = graph.nodes[prior]
            if n and (r.continued or r.aside or r.solo)
                and (not r.pronoun or r.pronoun == n.cue)
                and not r.ambiguous and not r.subject and not r.competing then entry.speaker = prior end
        end
        tick()
    end
    local cues = viewpoint(graph, ranges, context, scenes, turns, tick)
    refineTurns(graph, ranges, context, scenes, turns, cues, tick)
    recoverLongExchanges(graph, ranges, turns, scenes, tick)
    graph.assigned = 0
    for _, n in ipairs(graph.order) do
        n.seen_before_recovery = n.count >= 2
        n.count = 0
    end
    for i, entry in ipairs(graph.ranges) do
        local r = ranges[i]
        if not entry.speaker and r.recovery_name and not r.role and not r.ambiguous then
            local speaker = identity(graph, r.recovery_name)
            if speaker and speaker.seen_before_recovery and identity(graph, r.address) ~= speaker then
                entry.speaker = speaker.name
            end
        end
        if not entry.speaker and not r.role and not r.ambiguous and (r.tag_pronoun or (r.bare and r.ends)) then
            local match = recoverExchange(graph, ranges, scenes, cues, i)
            if match then entry.speaker = match.name end
        end
        tick()
        if entry.speaker then
            local n = graph.nodes[entry.speaker]
            n.count = n.count + 1
            graph.assigned = graph.assigned + 1
        end
    end
    for _, n in ipairs(graph.order) do n.seen_before_recovery = nil end
end

local expressions = set("eyes face lips voice jaw mouth tone sneer words brows smile laugh expression")
function Scenes.clues(r, before, after)
    if before == "" and after == "" then return end
    local subject, verb = before:match("(%u[%a'-]*)%s+(%l+)[^.!?]*%.%s*$")
    if subject and actions[verb] and not before:find("%sand%s+%u") and not before:find("%sbut%s") then r.action = subject end
    r.actor, r.verb = after:match("^%s*(%a+)%s+(%l+)")
    if not r.later and (r.actor == "he" or r.actor == "she")
        and (r.verb == "said" or r.verb == "asked" or r.verb == "whispered" or r.verb == "replied") then
        r.tag_pronoun = r.actor
    end
    r.hint = voiceHint(after)
    local owner, part = r.actor, r.verb
    if expressions[part] then r.expression = owner == "His" and "he" or owner == "Her" and "she" or nil end
    local title, action = after:match("^%s*[Tt]he%s+(%u%l+)%s+(%l+)")
    if title then r.title, r.verb = "the " .. title:lower(), action end
    if before:find("[,:]%s*$") then
        r.intro = before:match("(%u%l+)%s+%l+[^.!?]*[,:]%s*$")
    end
    r.colon = before:match(":%s*$") and not before:find("%swho%s")
    if r.colon then
        r.intro = before:match("(%a+)%s+said:%s*$") or r.intro
        if r.intro == "and" or r.intro == "had" then r.intro = nil end
        r.intro = before:match("(%u%l+),%s+said:%s*$") or before:match("^%s*(%u%l+):%s*$")
            or before:match("(%u%l+)'s voice") or before:match("(%u%l+)’s voice") or r.intro
    end
    r.inverted = after:match("^%s*said%s+the%s+(%u%l+)") or after:match("^%s*says%s+the%s+(%u%l+)")
    r.direct_role = r.role and r.role:match("^the (.+)$")
        or after:match("^%s*[Tt]he%s+(%a+)%s+said[.,]")
        or after:match("^%s*[Tt]he%s+(%a+)%s+asked[.,]")
    r.full_stop = before:match("%.%s*$") and not before:find("[;:]")
    if r.full_stop and not r.later and r.ends and not r.blocked then
        r.last_actor = before:match("(%u%l+)%s+%l+[^%u.!?]*%.%s*$")
    end
    if r.colon and r.later then
        r.delivery = before:match("(%u%l+),?%s+said:%s*$")
    end
    if not r.direct_role and not r.later then
        local role, verb = after:match("^%s*[Tt]he%s+(%a+)%s+(%l+)")
        if role and (gestures[verb] or actions[verb] or verb == "said" or verb == "asked") then
            r.direct_role = role
        elseif not r.actor and (r.colon or r.ends) then
            r.direct_role = before:match("^%s*The%s+(%a+)%s+%l")
        end
    end
    r.flow = r.join and not before:find("[,:]%s*$") and not before:find("listening") and not before:find("hearing")
    local shift = before:match("[%.!?]%s+(%u%l+)%s+%l")
    r.shift = shift and shift:lower()
    r.single_actor = r.later and before:match("^%s*%u%l+%s+%l")
        and not before:find("%s%u%l+%s+%l", 3) and not before:find("[.!?]%s+%S")
    local tail = owner == "I" and part
    r.narrates = (subject == "I" and r.action and r.ends and r.join)
        or (actions[tail] and not after:find("[.!?]%s+%u"))
    r.competing = before:find("%s%u%l+%s+%l") or before:find("hearing") or before:find("listening")
    r.solo = not r.competing and before:match("^%s*%u%l+%s+%l+,") and not before:find("[.!?]%s+%S")
end

return Scenes
