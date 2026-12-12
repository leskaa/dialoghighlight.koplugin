local COLOR_COUNT = 6
local Speakers = { COLOR_COUNT = COLOR_COUNT }

local function words(list)
    local set = {}
    for word in list:gmatch("%S+") do set[word] = true end
    return set
end

local speech = words([[
    said asked replied answered whispered shouted called added murmured muttered cried
    exclaimed remarked continued repeated protested insisted demanded responded announced
    explained yelled pleaded told suggested declared warned urged begged admitted agreed
    snapped hissed growled mumbled stammered interrupted retorted inquired enquired
    countered objected screamed sighed barked teased confessed offered promised
    ordered commanded rasped snarled cautioned blurted intoned prompted spoke
    ventured sneered quoted gasped wailed
    roared rumbled bellowed grated grunted mused panted wheezed thundered
    breathed croaked drawled stuttered interjected quipped spluttered
    grumbled complained noted guessed proclaimed
    says asks replies answers whispers shouts calls adds tells continues explains yells
]])
local excluded = words([[
    i you he she it we they one someone everyone nobody anybody somebody something
    then but and after before when once finally the a an yes no neither both
    this that these those who what where why how now later suddenly still
]])
local titles = words("mr mrs ms dr prof rev miss sir lady lord doctor captain professor")
local ranks = words("Baron Baroness Duke Duchess Count Countess Emperor Empress King Queen Prince Princess")
ranks["Reverend Mother"] = true
local manner = words("in with without as and into from after over")
local extended_tags = words("said asked spoke replied answered whispered called")
local particles = words("de la del da di van von der den du")
local objects = words("me him her us them you")
local words_with_object = words("told tells asked asks warned begged urged answered")
local links = words("then but and")
local pronouns = words("he she they")
local function adverb(word)
    return word and word:match("^[%l%-]+ly$")
end

-- Preserve periods inside titles and initials before splitting sentences.
local function undot(word)
    if titles[word:lower()] or word:match("^%u$") then return word .. " " end
    return word .. "."
end

local function normalize(text)
    if text:find("[\128-\255]") then
        text = text:gsub("’", "'"):gsub(" ", " "):gsub(" ", " "):gsub("—", ","):gsub("–", ",")
    end
    if text:find(".", 1, true) then text = text:gsub("(%a+)%.", undot) end
    return text
end

-- Normalize only the verb in a complete speech tag. Base forms such as
-- "say" also occur in instructions, so require a first-person subject.
local present, first_person = {}, {}
for pair in ([[
    say:said ask:asked tell:told reply:replied answer:answered whisper:whispered
    shout:shouted call:called add:added murmur:murmured mutter:muttered cry:cried
    demand:demanded yell:yelled snap:snapped growl:growled explain:explained
    insist:insisted continue:continued repeat:repeated warn:warned beg:begged
    hiss:hissed scream:screamed protest:protested admit:admitted bark:barked
    announce:announced suggest:suggested order:ordered grumble:grumbled
    remark:remarked declare:declared snarl:snarled interrupt:interrupted
    counter:countered agree:agreed respond:responded roar:roared bellow:bellowed
    sneer:sneered rumble:rumbled grunt:grunted plead:pleaded stammer:stammered
    mumble:mumbled echo:repeated quip:quipped retort:retorted
    tease:teased confess:confessed offer:offered command:commanded blurt:blurted
    wail:wailed interject:interjected
]]):gmatch("%S+") do
    local base, past = pair:match("(%a+):(%a+)")
    first_person[base] = past
    local third = base:gsub("([^aeiou])y$", "%1ie")
    present[third .. ((third:match("s$") or third:match("sh$")) and "es" or "s")] = past
end

local function tagSpeaker(clause, book)
    local tokens, verb = {}
    for token in clause:gmatch("%S+") do
        local i = #tokens + 1
        if i > 12 then return end
        local mapped = book and (tokens[1] == "I" and first_person[token] or present[token])
        if mapped then token = mapped end
        tokens[i] = token
        if speech[token:lower()] then
            if verb then return end
            verb = i
        end
    end
    if not verb then return end
    -- A narrator can speak while performing another action. Restrict this
    -- to an explicit first-person tag, never an action alone.
    if book and tokens[1] == "I" and verb == 2 then
        if tokens[3] == "as" and tokens[4] and extended_tags[tokens[2]] then return "@narrator" end
        if tokens[3] == "the" and #tokens == 4 and tokens[4]:match("^%l+$")
            and (tokens[2] == "asked" or tokens[2] == "told") then return "@narrator" end
    end
    local first, last = 1, #tokens
    if links[tokens[first]:lower()] then first = first + 1 end
    if adverb(tokens[first]) then first = first + 1 end
    if first == verb then
        first = verb + 1
        for i = first + 1, last - 1 do
            if tokens[i] == "in" or tokens[i] == "with" then
                last = i - 1
                break
            end
        end
        if adverb(tokens[last]) then last = last - 1 end
    else
        local tail = verb + 1
        if tokens[tail] == "out" or (tokens[verb] == "called" and tokens[tail] == "back") then
            tail = tail + 1
        end
        if adverb(tokens[tail]) then tail = tail + 1 end
        -- A delivery phrase or accompanying action can follow a complete tag.
        if tail < last and manner[tokens[tail]] and extended_tags[tokens[verb]:lower()] then
            tail = last + 1
        end
        if tail <= last then
            local role
            -- An addressee is never the speaker.
            if tokens[tail] == "to" then
                tail = tail + 1
                role = tokens[tail] == "the" and tail + 1 == last and tokens[last]:match("^%l+$")
            elseif not words_with_object[tokens[verb]:lower()] then
                return
            end
            if not role and (tail ~= last or not (objects[tokens[tail]] or tokens[tail]:match("^%u"))) then return end
        end
        last = verb - 1
        if adverb(tokens[last]) then last = last - 1 end
        if tokens[last] == "had" then last = last - 1 end
    end
    if first > last then return end
    if book and first == last and tokens[first] == "I" and verb > first then
        return "@narrator"
    end
    if first == last and pronouns[tokens[first]:lower()] then
        return nil, tokens[first]:lower()
    end
    if tokens[first]:lower() == "the" then
        local rank = table.concat(tokens, " ", first + 1, last)
        if ranks[rank] then return "the " .. rank:lower() end
        return
    end
    if titles[tokens[first]:lower()] then first = first + 1 end
    if first > last or last - first > 4 then return end
    for i = first, last do
        local part = tokens[i]
        local key = part:lower()
        if not (i > first and i < last and particles[part]) then
            if excluded[key] or part:match("^‘") or part:match("^“")
                or not part:match("^[A-Z\128-\255][%a\128-\255'%-]*$")
                or key:match("'s$") then return end
        end
        tokens[i] = key
    end
    return table.concat(tokens, " ", first, last)
end

-- In an inverted tag, a following delivery phrase can contain another
-- name or speech verb. Parse only the subject before that phrase.
local inverted_verbs = words("said asked replied answered whispered shouted muttered cried called")
function Speakers.invertedName(after)
    local verb, tail = after:match("^%s*(%l+)%s+(.+)")
    if not inverted_verbs[verb] then return end
    tail = normalize(tail)
    local subject, rest = tail:match("^(.-)([.!?;,:].*)$")
    subject = subject or tail
    -- A colon introduces the next quote rather than attributing this one.
    if rest and rest:match("^:") then return end
    local name = {}
    for word in subject:gmatch("%S+") do
        if #name > 0 and (manner[word] or word == "at" or word == "again" or word == "back"
            or word == "very" or adverb(word)) then break end
        name[#name + 1] = word
    end
    return tagSpeaker(verb .. " " .. table.concat(name, " "), true)
end

function Speakers.deliveryName(after)
    local name, tag, phrase = after:match("^%s*(%u[%a'%-]+)%s+(%l+)%s+(%l+)%s")
    if name and inverted_verbs[tag] and (phrase == "as" or phrase == "while") then
        return tagSpeaker(name .. " " .. tag, true)
    end
end

-- Preserve the subject of a speech introduction through a relative
-- clause, a fronted subordinate clause, or an adverb set off by commas.
function Speakers.introName(before)
    if not before:match("[,:]%s*$") then return end
    before = normalize(before)
    local subject, tag = before:match("^%s*([^,.!?;:]+),%s+who%s+[^,.!?;:]+,%s*(%l+)[,:]%s*$")
    if subject and inverted_verbs[tag] then return tagSpeaker(subject .. " " .. tag, true) end
    if before:match("^%s*When%s") or before:match("^%s*After%s") or before:match("^%s*As%s") then
        subject, tag = before:match("%s([%u][%a'%-]+)%s+(%l+)[,:]%s*$")
        if subject and inverted_verbs[tag] then return tagSpeaker(subject .. " " .. tag, true) end
    end
    local actor, action, description, speech_verb = before:match(
        "^%s*(%u[%a'%-]+)%s+(%l+)([^%u,.!?;:]*)%s+and%s+(%l+)[,:]%s*$")
    if actor and inverted_verbs[speech_verb] and action ~= "heard" and action ~= "watched"
        and not description:find("%f[%a]who%f[%A]") and not description:find("%f[%a]that%f[%A]")
        and not description:find("%f[%a]but%f[%A]") and not description:find("%f[%a]while%f[%A]")
        and not description:find("%f[%a]and%f[%A]") then
        return tagSpeaker(actor .. " " .. speech_verb, true)
    end
    local opening, last = before:match("^%s*(%u[%a'%-]+)%s+[^%u.!?;:]+%.%s*(%u[%a'%-]+%s+%l+[,:])%s*$")
    if opening and last and (opening == "I" or last:match("^%S+") == opening) then
        return tagSpeaker(last:sub(1, -2), true)
    end
    local clause, modifier = before:match("([^,.!?;:]+),%s*(%l+),%s*$")
    if clause and adverb(modifier) then return tagSpeaker(clause, true) end
end

-- Only inspect short pieces of narration directly beside each quote.
function Speakers.attribute(before, after, has_next_quote, split, book)
    if before == "" and after == "" then return end
    local before_name, pre
    if before ~= "" then
        before = normalize(before)
        local stop = before:find("[,:]%s*$")
        if stop then
            local start = stop - 1
            while start > 0 and not before:sub(start, start):find("[.!?;,:]") do start = start - 1 end
            before_name, pre = tagSpeaker(before:sub(start + 1, stop - 1), book)
        end
    end
    if after == "" then return before_name, nil, pre end
    local dash = after:match("^%s*—") or after:match("^%s*–")
    local clause, punctuation, rest = normalize(after):match("^%s*,?%s*([^.!?;,:]+)([.!?;,:]?)(.*)$")
    local after_name, post
    if clause then after_name, post = tagSpeaker(clause, book) end
    local adjacent = has_next_quote and rest and rest:match("^%s*$")
    -- A comma inside the first quote marks a split sentence. Otherwise
    -- a comma or colon after the tag usually introduces the next speaker.
    if adjacent and (punctuation == ":" or (punctuation == "," and not (split or dash))) then
        after_name, post = nil, nil
    end
    local name = before_name or after_name
    local pronoun = pre or post
    if adjacent and (punctuation == "." or punctuation == "," and (split or dash)) then
        return name, after_name or (split and before_name or nil), pronoun, post
    end
    return name, nil, pronoun
end

-- Learn only from explicit tags, never from inferred speakers. A short action
-- with one named subject is stronger evidence than the order of turns.
local actions = words([[
    looked shook stared turned took glared swallowed knelt straightened held sat
    studied opened moved nodded smiled paused sighed stepped stood frowned rose
    watched leaned hesitated blinked laughed shrugged closed pointed glanced
    sensed found released focused withdrew felt began weighed drew gripped
]])
local title_pronouns = {
    ["the duke"]="he", ["the baron"]="he", ["the emperor"]="he", ["the count"]="he",
    ["the duchess"]="she", ["the baroness"]="she", ["the empress"]="she", ["the countess"]="she",
}
local gestures = words([[
    glanced turned looked stared shook grinned nodded frowned paused sighed smiled
    shrugged stiffened leaned scowled blinked straightened hesitated waved gestured
    swallowed stepped stood sat raised lifted pointed faced chuckled glared
]])
local present_gestures = words([[
    glances turns looks stares shakes grins nods frowns pauses sighs smiles
    shrugs stiffens leans scowls blinks straightens hesitates waves gestures
    swallows steps stands sits raises lifts points faces chuckles glares
]])
local function isGesture(verb, book)
    return gestures[verb] or (book and present_gestures[verb])
end
local tag_actions = words([[
    stopped stirred passed pressed noted gave met saw indicated reached took returned
    composed came hid threw tried cleared slid moved put pulled swung hung set twisted
]])

-- Keep the grammatical subject of "Nell turned to Jo, said: …".
-- A new clause with its own subject must not inherit the first one.
local function actionSubject(text, has_tag, book)
    local name, rest = text:match("^%s*([A-Z][%a'%-]+)%s+(.+)$")
    if not name then return end
    if name == "The" then
        local title, tail = rest:match("^(%u%l+)%s+(.+)$")
        if not ranks[title] then return end
        name, rest = "the " .. title, tail
    elseif excluded[name:lower()] or titles[name:lower()] then
        return
    end
    local verb, tail = rest:match("^(%l+)(.*)$")
    if not isGesture(verb, book) and not (has_tag and (actions[verb] or tag_actions[verb])) then return end
    if tail:find("[.!?;:]") or tail:match(",%s*%u") or tail:find("%sbut%s")
        or tail:find("%sand%s") or tail:find("%swho%s") or tail:find("%sthat%s")
        or tail:find("%swhen%s") or tail:find("%swhile%s") or tail:find("%sas%s") then return end
    return name:lower(), tail
end

local function fromAction(before, standalone, book)
    local action, verb = before:match("^%s*(.-),%s*(%l+)[,:]%s*$")
    if not verb then action, verb = before:match("^%s*(.-)%s+and%s+(%l+)[,:]%s*$") end
    if speech[verb] then return actionSubject(action, true, book) end
    if standalone then
        action = before:match("^%s*(.-)%.%s*$")
        if action then
            local name, tail = actionSubject(action, false, book)
            if name and not tail:find("%u") and not tail:find("%sto%s") and not tail:find("%she%s")
                and not tail:find("%sshe%s") and not tail:find("%sthey%s") then return name end
        end
    end
end

-- An object of a glance or gesture isn't a new subject. Accept a single
-- addressee at the end, but reject a second sentence or independent clause.
local function resumedSpeaker(before, book)
    -- A single dependent action can interrupt a named speaker's line.
    -- Reject sentence breaks and indications of another voice.
    local clause, aside = before:match("^%s*([^.!?,:;]+),%s+([^.!?;:]+)[.,]%s*$")
    if aside then
        local action = aside:gsub("^%l+ly%s+", "")
        if not (action:match("^%l+ing%f[%A]") or action:match("^his eyes ")
            or action:match("^her eyes ")) then return end
        if action:match("^hearing ") or action:match("^listening ") or action:match("^reading ")
            or action:find("%sbut%s") or action:find("%sand%s+%u") then return end
        for word in action:gmatch("%a+") do
            if speech[word] then return end
        end
        return tagSpeaker(clause, book)
    end
    local tag, p, action, tail = before:match("^%s*([^.!?,:;]+)%.%s+(%u%l+)%s+(%l+)([^.!?;:]*)%.%s*$")
    if not p or not pronouns[p:lower()] or not (isGesture(action, book) or actions[action]) then return end
    if tail:find("%u") and not (tail:match("^[%l%s]*%sat%s%u[%l%-]+$")
        or tail:match("^[%l%s]*%sto%s%u[%l%-]+$")) then return end
    if book and (tag:match("^I%s") or tag:match("%stells?%s") or tag:match("%sasks%s")) then return end
    if tail:find("%sand%s") or tail:find("%sbut%s") or tag:match("%sto%s")
        or tag:match("%sasked%s") or tag:match("%stold%s") then return end
    local name = tagSpeaker(tag, book)
    if name and (not title_pronouns[name] or title_pronouns[name] == p:lower()) then return name end
end

local extra_actions = words([[
    stopped slipped wiped kept settled touched arrived gasped cursed checked walked
    dug narrowed clutched bowed flinched winced crossed grunted grimaced backed
    strode crouched squatted touched
]])
local possessives = { his = "he", her = "she", their = "they" }
local body = words("eyes eye face head hands hand arms arm voice brow lips shoulders mouth fingers chin nose teeth")

-- Descriptions are candidates only. Require corroboration during the
-- book pass before giving any of them a color.
local roles = words("man woman boy girl child pilot guard banker captain soldier officer priest doctor nurse driver servant messenger governor general king queen prince princess")
local descriptors = words("old young tall short taller shorter blonde blond elderly younger older other dark pale thin bald large little")
local relatives = words("mother father son daughter brother sister husband wife")
local function description(text)
    local article, role, verb = text:match("^%s*(%a+)%s+(%a+)%s+(%l+)%s*[.,!?:;]")
    if not article then
        local adjective, noun, tag = text:match("^%s*[Tt]he (%l+) (%l+) (%l+)%s*[.,!?:;]")
        if descriptors[adjective] and roles[noun] and (speech[tag] or present[tag]) then
            return "the " .. adjective .. " " .. noun
        end
        return
    end
    article = article:lower()
    if not (speech[verb] or present[verb]) then return end
    if article == "the" then
        if role:match("^%u%l+$") and not role:match("s$") then return "the " .. role:lower() end
        if roles[role] then return "the " .. role end
    elseif (article == "his" or article == "her" or article == "my") and relatives[role] then
        return article .. " " .. role
    end
end

local function narratorBeat(text)
    local action = text:match("^%s*I%s+([^.!?;:,]+)%.%s*$")
    if not action then return false end
    return action == "nod" or action == "shrug" or action == "smile" or action == "frown"
        or action == "shake my head" or action == "pause" or action == "laugh"
        or action == "sigh" or action == "grin" or action == "chuckle"
        or action == "raise my eyebrows"
end

function Speakers.context(range, before, after, standalone, later, book)
    if book and not range.speaker and not range.pronoun then
        range.role = description(after)
        if (standalone or later and after:match("^%s*$")) and narratorBeat(before) then
            range.local_speaker = "@narrator"
            return
        end
        if after:match("^%s*$") and later and before:match("^[^.!?;:,]+[.,]%s*$") then
            range.role_bridge = description(before)
        end
    end
    if range.speaker then
        range.explicit = true
        local tag, cue = after:match("^%s*([^.!?,:;]+)%.%s+(%u%l+)%s+%l")
        if cue and pronouns[cue:lower()] and tagSpeaker(tag, book) == range.speaker
            and not tag:find("%sto%s") and not tag:find("%sasked%s") and not tag:find("%sasks%s")
            and not tag:find("%stells%s") and range.speaker ~= "@narrator" then
            range.cue = cue:lower()
        elseif after:find(",", 1, true) then
            local owner, part = after:match("^%s*%u[%a'%-]+%s+%l+,%s+(%l+)%s+(%l+)")
            if body[part] then range.possessive = possessives[owner] end
        end
    elseif range.pronoun and not range.continued then
        before = before:gsub("%s+" .. range.pronoun:gsub("^%l", string.upper) .. "%s+%l+[,:]%s*$", "")
        local subject, action, rest = before:match("^%s*([A-Z][%a'%-]+)%s+(%l+)(.*)$")
        if subject and not excluded[subject:lower()] and (actions[action] or isGesture(action, book) or extra_actions[action]) then
            local second = rest:match("%sand%s+(%l+)")
            if rest:find("%u") or (second and not isGesture(second, book) and not extra_actions[second])
                or rest:match("%sbut%s+he%s") or rest:match("%sbut%s+she%s") then
                range.ambiguous = true
            else
                range.subject = subject:lower()
                range.action_only = extra_actions[action] or second ~= nil
            end
        elseif before:match("^%s*The ") then
            local rank, tail = actionSubject(before:gsub("%.%s*$", ""), true, book)
            if rank and not tail:find("%u") then range.subject = rank end
        end
    elseif not range.pronoun and before ~= "" and (after:match("^%s*$") or after:match("^%s*%u")) then
        if later then
            range.local_speaker, range.resume_pronoun = resumedSpeaker(before, book)
            local p, verb, tail = before:match("^%s*(%u%l+)%s+(%l+)([^.!?;:]*)%.%s*$")
            if p and pronouns[p:lower()] and (isGesture(verb, book) or actions[verb])
                and not tail:find("%u") and not tail:find("%sand%s") then range.bridge = p:lower() end
        else
            range.local_speaker = fromAction(before, standalone, book)
        end
    end
end

-- Keep corroborating evidence inside the existing scan window. A conflicting
-- observation disables the association. Inferred turns never train the map.
local function observe(map, name, cue)
    if map[name] == nil then map[name] = cue
    elseif map[name] ~= cue then map[name] = false end
end

local MIN_SCORE = 4
local function resolve(range, cues, last, other, crowded, same_paragraph)
    if range.ambiguous then return end
    local p = range.pronoun
    local candidate = range.subject or (same_paragraph and last or other)
    if not candidate then return end
    local cue = cues[candidate]
    if cue == nil then cue = title_pronouns[candidate] end
    if cue ~= nil and cue ~= p then return end
    local score = range.subject and 4 or 0
    if cue == p then score = score + 3 end
    if same_paragraph then
        score = score + 1
    elseif last and not crowded and cues[last] ~= false and (cues[last] or title_pronouns[last]) ~= p then
        score = score + 1
    end
    if score >= MIN_SCORE then return candidate end
end

-- Only resolve short forms that identify one full name in this local window.
local function register(aliases, name)
    -- A role is a local identity, never a first name or surname.
    if name:sub(1, 4) == "the " then return end
    local first, last = name:match("^(%S+)%s+.-(%S+)$")
    if first then
        for _, key in ipairs({first, last}) do
            if aliases[key] == nil then aliases[key] = name
            elseif aliases[key] ~= name then aliases[key] = false end
        end
    end
end

function Speakers.infer(ranges, previous)
    local aliases = {}
    if previous then
        for name in pairs(previous.names) do register(aliases, name) end
    end
    for _, range in ipairs(ranges) do
        if range.speaker then register(aliases, range.speaker) end
    end
    local evidence, previous_paragraph = {}, nil
    for _, r in ipairs(ranges) do
        if previous_paragraph and r.paragraph > previous_paragraph + 1 then evidence = {} end
        previous_paragraph = r.paragraph
        r.scene = evidence
        local key = r.speaker or r.subject
        local cue = r.cue or r.possessive or r.pronoun
        if key and cue and not r.continued then
            if aliases[key] ~= nil then key = aliases[key] end
            if key then observe(evidence, key, cue) end
        end
    end
    local last, other, paragraph, guesses, crowded
    local alternating = 0
    local cues = {}
    for _, range in ipairs(ranges) do
        if paragraph and range.paragraph > paragraph + 1 then
            last, other, guesses, crowded = nil, nil, nil, nil
            alternating = 0
            cues = {}
        end
        local name = range.speaker
        if not name and not range.local_speaker and previous and
            not (previous.local_only and previous.local_only[range[1]]) then name = previous.quotes[range[1]] end
        if name and aliases[name] ~= nil then name = aliases[name] or nil end
        if range.speaker then
            guesses = 0
            -- After a third voice, require four explicit A-B-A-B turns
            -- before resuming guesses. Split quotes count as a single turn.
            if paragraph ~= range.paragraph then
                if alternating > 0 and name == other and other then
                    alternating = alternating + 1
                    if alternating >= 4 then crowded = nil end
                else
                    alternating = alternating > 0 and name ~= last and 2 or 1
                end
            elseif name ~= last then
                alternating = 0
            end
            local cue = range.cue or range.pronoun
            if name and cue then
                if cues[name] == nil then cues[name] = cue
                elseif cues[name] ~= cue then cues[name] = false end
            end
        elseif not name and range.pronoun then
            if range.subject and aliases[range.subject] ~= nil then
                range.ambiguous = not aliases[range.subject]
                range.subject = aliases[range.subject] or nil
            end
            if range.continued and paragraph == range.paragraph then
                name = last
            elseif range.subject or (guesses and guesses < 4) then
                name = resolve(range, cues, last, other, crowded, paragraph == range.paragraph)
                if range.action_only then
                    range.local_speaker, name = name, nil
                end
                guesses = (guesses or 0) + 1
            end
        elseif not name and range.bare and not crowded and last and other and guesses and guesses < 4 then
            if not range.address or other ~= range.address:lower() then name = other end
            guesses = guesses + 1
        end
        if not range.speaker then alternating = 0 end
        range.speaker = name
        if name then
            if other and name ~= last and name ~= other then crowded = true end
            if name ~= last then last, other = name, last end
        else
            last, other, guesses, crowded = nil, nil, nil, nil
        end
        paragraph = range.paragraph
    end
    -- Weaker evidence colors just this quote. It must not seed a run of
    -- alternating guesses, change aliases, or overwrite established turns.
    local prior, first, second, first_at, second_at, third_at
    for _, range in ipairs(ranges) do
        local index = range.paragraph
        evidence = range.scene
        if prior and index > prior.paragraph + 1 then
            first, second, third_at = nil, nil, nil
        end
        local name = range.local_speaker
        if not range.speaker and prior and prior.paragraph == range.paragraph
            and prior.pronoun and (range.resume_pronoun == prior.pronoun or
                (range.continued and range.pronoun == prior.pronoun)) then
            name = prior.speaker
        elseif not range.speaker and range.pronoun and range.clean_start and not range.continued and not range.ambiguous
            and not range.subject and second and index - second_at <= 4
            and (not third_at or index - third_at > 4) and prior.paragraph < index then
            -- A unique match among two recently named voices. If only one
            -- association is known, also require a clean alternating turn.
            local p = range.pronoun
            local a, b = evidence[first], evidence[second]
            if a == nil then a = title_pronouns[first] end
            if b == nil then b = title_pronouns[second] end
            if a == p and b and b ~= p then
                name = first
            elseif b == p and a ~= false and a ~= p and (a or prior.speaker == first) then
                name = second
            end
            if name and title_pronouns[name] and title_pronouns[name] ~= p then name = nil end
        elseif not range.speaker and not range.pronoun and range.bridge and prior
            and prior.paragraph == index and prior.speaker then
            local cue = evidence[prior.speaker]
            if cue == nil then cue = title_pronouns[prior.speaker] end
            if cue == nil or cue == range.bridge then name = prior.speaker end
        end
        if range.explicit and range.speaker then
            if first ~= range.speaker then
                if second ~= range.speaker and second then third_at = second_at end
                second, second_at = first, first_at
                first = range.speaker
            end
            first_at = index
        end
        if name and not range.speaker then
            if aliases[name] ~= nil then name = aliases[name] end
            range.speaker = name or nil
            range.local_only = true
        end
        prior = range
    end
    return aliases
end

function Speakers.colorize(visible, boxes, previous, aliases, preferred)
    local history = { quotes = {}, names = {}, local_only = {} }
    local used = {}
    -- Keep a returning voice in its preferred slot during a collision,
    -- then prioritize frequent voices. Reserve all defaults before reuse.
    if preferred then
        local counts, names = {}, {}
        for _, r in ipairs(visible) do
            local name = r.speaker
            if name then
                if not counts[name] then names[#names + 1] = name end
                counts[name] = (counts[name] or 0) + 1
            end
        end
        table.sort(names, function(a, b)
            if previous then
                local keep_a = previous.names[a] == preferred[a]
                local keep_b = previous.names[b] == preferred[b]
                if keep_a ~= keep_b then return keep_a end
            end
            if counts[a] == counts[b] then return a < b end
            return counts[a] > counts[b]
        end)
        for _, name in ipairs(names) do
            local slot = preferred[name]
            if not used[slot] then history.names[name], used[slot] = slot, true end
        end
        previous = nil
    end
    -- Reserve the colors of recurring speakers before assigning any new ones.
    if previous then
        local expanded = {}
        for key, full in pairs(aliases or {}) do
            if full and previous.names[key] then
                expanded[full] = expanded[full] or previous.names[key]
            end
        end
        for _, range in ipairs(visible) do
            local name = range.speaker
            local color = name and (previous.names[name] or expanded[name])
            if color then
                history.names[name] = color
                used[color] = true
            end
        end
    end
    local reuse = 1
    local colors = {}
    for _, range in ipairs(visible) do
        local name = range.speaker
        local color = name and history.names[name]
        if name and not color then
            for slot = 1, COLOR_COUNT do
                if not used[slot] then
                    color = slot
                    break
                end
            end
            if not color then
                color = preferred and preferred[name] or reuse
                reuse = reuse % COLOR_COUNT + 1
            end
            used[color] = true
            history.names[name] = color
        end
        if name then history.quotes[range[1]] = name end
        if range.local_only then history.local_only[range[1]] = true end
        if color then
            for i = range.first_box, range.last_box do colors[i] = color end
        end
    end
    boxes.speaker_colors = colors
    return history
end

return Speakers

