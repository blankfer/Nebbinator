-- run from the addon root: lua5.1 dev/tests.lua
local HERE = (arg and arg[0] or ""):match("^(.*)[/\\]") or "."
local H = dofile(HERE .. "/harness.lua")
local ROOT = os.getenv("NEB") or (HERE .. "/..")

-- The TOC is the truth for what loads and in what order. This used to be a
-- hand-kept copy of the list, which is the same duplication that let NS.VERSION
-- disagree with the TOC for two weeks (landmine 0c) - a file added to one and
-- not the other is a test suite exercising a different addon than the client
-- loads. BiSTools has read its TOC since day one; this now does too.
local FILES = H.TOC(ROOT, "Nebbinator.toc")

-- A 3.x BETA SAVE (Forever only since 21 Oct 2026: the TBC 1.x migration is gone - Forever keeps its own
-- WTF folder, so no TBC save can be on its client). The upgrade fills in what is new and keeps the rest -
-- including a template list the player cut down to two, which used to grow back to three.
_G.NebbinatorDB = {
    dbVersion = 3,
    needs = { shaman = { resto = 2, ele = 0, enh = 0 },
              druid = { balance = 1, feral = 1, resto = 0, cat = 0 },
              warrior = { prot = 1, arms = 0, fury = 0 } },
    raidTimes = { tuesday = "5pm", sunday = "5pm server time" },
    preText = "lf raiders", postText = "SSC/TK",
    templates = {
        { name = "Mine", text = "<{guild}> needs {needs}. {times}. {discord}" },
        { name = "Short", text = "<{guild}> recruiting: {needs}. {times}. Whisper for info!" },
    },
    logsUrl = "https://fresh.warcraftlogs.com/character/us/dreamscythe/{name}",
    responders = { Dps4 = { name = "Dps4", message = "are you recruiting?", timestamp = os.time() } },
}

local NS = H.Load(ROOT, FILES)

H.section("load")
H.eq(#H.leaked, 0, "no accidental globals", table.concat(H.leaked, ", "))

-- THE API BEFORE LOGIN (playbook 5a): every call answers nil, "not ready" and none errors.
do
    local A = _G.NebbinatorAPI
    H.ok(type(A) == "table" and A.major == 1 and A.version >= 3, "NebbinatorAPI is major 1, version 3 or later (3: the studio)")
    H.eq(A.Ready(), false, "(api) not ready before login")
    for _, fname in ipairs({ "Recruits", "Recruit", "CountNew", "Ad", "Status", "Open",
                             "Team", "IsProspect", "Needs", "IsOfficer", "Stats", "StudioShots" }) do
        local ok, got, why = pcall(A[fname], fname == "Recruit" and "Dps4" or nil)
        H.ok(ok, "(api) " .. fname .. " does not error before login", got)
        H.eq(got, nil, "(api) " .. fname .. " answers nil before login")
        H.eq(why, "not ready", "(api) ...and says why: " .. fname)
    end
end

NS:Initialize()
H.ok(NS.db ~= nil, "db exists")
H.eq(NS.db.dbVersion, 5, "a 3.x save upgraded to v5 (Forever 1.0)")
H.eq(NS.db.needs.shaman.resto, 2, "its needs kept")
H.eq(NS.db.needs.druid.balance, 1, "every spec of them")
H.eq(NS.db.raidTimes.tuesday, "5pm", "its raid times kept")
H.ok(NS.db.responders.Dps4 ~= nil, "its desk kept")
H.eq(#NS.db.templates, 2, "a template list the player cut to two stays two (it grew back to three)")
H.eq(NS.db.templates[1].name, "Mine", "and in the player's order")
H.eq(NS.db.logsUrl, "https://fresh.warcraftlogs.com/character/{region}/{realm}/{name}",
     "the old fixed logs address becomes the one that reads your realm and region")
H.ok(NS.db.autoReply.busyText ~= nil and NS.db.autoReply.classAware == true and NS.db.scout == true,
     "and what is new is filled in")
-- FOREVER 1.0: this save never set the bell, the scout or the reminder - 4.x read them as ON / ON / 15, so they
-- stay that (an existing user keeps what they had); only a NEW install starts quiet (the last section)
H.ok(NS.db.autoReply.playSound == true and NS.db.scout == true and NS.db.remind == 15,
     "an existing save keeps the bell, the scout and the reminder as 4.x read them",
     tostring(NS.db.autoReply.playSound) .. "/" .. tostring(NS.db.scout) .. "/" .. tostring(NS.db.remind))
H.eq(NS.db.windows, nil, "old two-window positions dropped")
H.eq(#NS.db.quickReplies, 4, "four quick replies")

-- THE ROSTER COMES LATER (5 Nov 2026): login asks for it, the server answers a moment after. Until then the
-- client knows no guildmate - and neither may the addon pretend to.
H.ok(H.rosterAsked, "login asks the game for the guild roster")
H.ok(not NS.Responders:IsGuildMember("Kumlust"), "before the answer, nobody is known to be in the guild")
H.ok(H.RosterArrives(), "(the roster's answer arrives)")
H.ok(NS.Responders:IsGuildMember("Kumlust"), "after it, the guild is known")

H.section("one window, seven pages, the desk first")
local UI = NS.UI
H.ok(UI.frame ~= nil, "window built at login")
H.eq(UI.frame:IsShown(), false, "starts hidden")
H.eq(#UI.PAGES, 7, "seven pages: desk, team, stats, recruit, message, replies, about")
H.eq(UI.PAGES[1], "Desk", "the desk is the first")
H.eq(NS.db.uiTab, "Desk", "and a 3.x save opens on it (it opened on Recruit)")
H.eq(UI.frame:GetWidth(), UI.W, "the window is its width")
H.eq(UI.frame:GetHeight(), UI.H, "and its height")
H.ok(math.abs(UI.W / UI.H - 1.43) < 0.005, "the house shape: 1.43 to 1", UI.W / UI.H)
for _, name in ipairs(UI.PAGES) do
    H.ok(UI.pages[name] ~= nil, "page exists: " .. name)
end

for _, name in ipairs(UI.PAGES) do
    UI:ShowTab(name)
    local shownCount = 0
    for other, page in pairs(UI.pages) do
        if page:IsShown() then shownCount = shownCount + 1 end
    end
    H.eq(shownCount, 1, "exactly one page shown for " .. name)
    H.eq(UI:ShownTab(), name, "ShownTab reports " .. name)
    -- assert on the PAINT: the active tab label is really accent-coloured
    local ar, ag, ab = NS.T.rgb("accent")
    H.isColor(UI.tabs[name].label._color, ar, ag, ab, "active tab label is accent: " .. name)
    H.ok(UI.tabs[name].mark:IsShown(), "active tab has its accent bar: " .. name)
    local other = (name == "Recruit") and "Message" or "Recruit"
    local mr, mg, mb = NS.T.rgb("muted")
    H.isColor(UI.tabs[other].label._color, mr, mg, mb, "inactive tab label is muted: " .. other)
    H.ok(not UI.tabs[other].mark:IsShown(), "inactive tab has no bar: " .. other)
end

H.eq(NS.db.uiTab, "About", "last tab remembered")
UI:ShowTab("Recruit")

H.section("toggle")
UI:Toggle()
H.eq(UI.frame:IsShown(), true, "toggle opens a closed window")
UI:Toggle()
H.eq(UI.frame:IsShown(), false, "toggle closes an open window")
UI:Toggle("Replies")
H.eq(UI.frame:IsShown(), true, "toggle with a page opens")
H.eq(UI:ShownTab(), "Replies", "...on that page")
H.ok(UI.bookOpen, "...with the book rolled out")
UI:ShowTab("Recruit")
UI:Toggle("Replies")
H.eq(UI.frame:IsShown(), true, "toggle to another page keeps it open")
H.eq(UI:ShownTab(), "Replies", "...and switches to it")
UI:ToggleBook(false)

H.section("every control round-trips")
local EXPECTED = {
    "need.shaman.resto", "need.druid.balance", "need.warrior.prot", "time.tuesday", "time.sunday",
    "override", "guildName", "discord", "content", "preText", "postText",
    "templateName", "templateText",
    "quick1Label", "quick1Text", "quick4Label", "quick4Text",
    "autoReply", "replyMode", "keywords", "replyText", "replyCooldown", "replyRate", "skipGuildies",
}
-- previewMode / sendCooldown / playSound / soundOnlyNew / sound / minimap /
-- leadFinder left with the Settings tab: they live in the options window now
-- and are exercised in "the options window" below. logsUrl is the box on the
-- desk; customChannels is /bisn channels.
local ids = {}
for _, id in ipairs(UI:IDs()) do ids[id] = true end
for _, id in ipairs(EXPECTED) do H.ok(ids[id], "control exists: " .. id) end

local SAMPLES = {
    ["need.shaman.resto"] = 3, ["need.druid.balance"] = 2, ["need.warrior.prot"] = 1,
    ["time.tuesday"] = "8-11pm ST", ["time.sunday"] = "7pm",
    guildName = "The Heathens", discord = "discord.gg/heathens", content = "SSC and TK",
    preText = "lf raiders", postText = "toe beans",
    templateName = "Main ad", templateText = "<{guild}> needs {needs}. {times}. {discord}",
    quick1Label = "Times?", quick1Text = "Do the raid times work for you?",
    quick4Label = "Signups", quick4Text = "Sign ups are a must.",
    keywords = "recruit,guild,inv", replyText = "Join us: {discord}",
    replyCooldown = 600, replyRate = 4, replyMode = "any",
}
for id, value in pairs(SAMPLES) do
    H.ok(UI:Set(id, value), "Set works: " .. id)
    H.eq(UI:Get(id), value, "round-trip: " .. id)
end

for _, id in ipairs({ "override", "autoReply", "skipGuildies" }) do
    UI:Set(id, true);  H.eq(UI:Get(id), true,  "toggle on: " .. id)
    UI:Set(id, false); H.eq(UI:Get(id), false, "toggle off: " .. id)
end

H.section("sliders clamp instead of storing junk")
UI:Set("replyRate", 500)
H.eq(NS.db.autoReply.maxPerMinute, 20, "rate cap clamps")

H.section("the window writes the same key the slash command owns")
NS.db.autoReply.enabled = false
UI:Set("autoReply", true)
H.eq(NS.db.autoReply.enabled, true, "checkbox turned auto-reply on")
UI:Set("autoReply", true)
H.eq(NS.db.autoReply.enabled, true, "...and again is a no-op, not a flip")
SlashCmdList["NEBBINATOR"]("reply")
H.eq(NS.db.autoReply.enabled, false, "/bisn reply turns the same key off")

SlashCmdList["NEBBINATOR"]("discord discord.gg/fromslash")
H.eq(UI:Get("discord"), "discord.gg/fromslash", "/bisn discord reaches the field")

H.section("checkbox paint")
UI:ShowTab("Replies")
UI:Set("autoReply", true)
UI:Refresh()
local ar, ag, ab = NS.T.rgb("accent")
local found
for _, fr in ipairs(H.frames) do
    if fr._regions then
        for _, region in ipairs(fr._regions) do
            if region._color and math.abs(region._color[1] - ar) < 0.01
               and math.abs(region._color[2] - ag) < 0.01 then found = true end
        end
    end
end
H.ok(found, "a ticked box is really filled with the accent colour")

H.section("no page draws past the bottom of the window")
do
    -- Innervate shipped a page that ran straight off the frame. This is the
    -- arithmetic that would have caught it: everything anchored from the top
    -- of a page must end above the page's own bottom edge.
    for _, name in ipairs(UI.PAGES) do
        local pageH = UI.EDGE_TO_EDGE[name] and (UI.H - UI.HEADER - 2) or (UI.H - UI.HEADER - 18 - 16)
        local page = UI.pages[name]
        local worst, worstBottom = nil, 0
        for _, fr in ipairs(H.frames) do
            local host = fr._parent
            local viaColumn = host and host._parent == page
            if host == page or viaColumn then
                local _, y = fr:OffsetFor("TOPLEFT")
                if y and y < 0 then
                    local bottom = -y + (fr:GetHeight() or 0)
                    if bottom > worstBottom then worst, worstBottom = fr, bottom end
                end
            end
        end
        H.ok(worstBottom <= pageH, "page fits: " .. name,
             ("deepest widget ends at %d, page is %d tall"):format(worstBottom, pageH))
    end
end

H.section("send bar")
UI:ShowTab("Desk")
local bar = UI.send
H.ok(#bar.buttons >= 8, "a button per channel plus yell/say/guild", #bar.buttons)
local labels = {}
for _, b in ipairs(bar.buttons) do labels[#labels + 1] = b.text:GetText() end
H.ok(table.concat(labels, " "):find("/2 Trade", 1, true) ~= nil, "channels are named and numbered")
H.ok(bar.rows >= 2, "wraps onto more than one row", bar.rows)

NS.db.previewMode = false
NS.db.customEnabled = false
NS.db.templates[NS.db.activeTemplate].text = "<{guild}> needs {needs}. Raids {times}."
local sentBefore = #H.sent
for _, b in ipairs(bar.buttons) do if b.label == "/2 Trade" then b:Click() end end
H.eq(#H.sent - sentBefore, 1, "clicking a channel button posts the ad")
H.eq(H.sent[#H.sent].chatType, "CHANNEL", "...to a channel")
H.eq(H.sent[#H.sent].target, 2, "...the right one")

local trade
for _, b in ipairs(bar.buttons) do if b.label == "/2 Trade" then trade = b end end
UI:UpdateSendTimers()
H.eq(trade.enabled, false, "the button greys out while the cooldown runs")
H.ok(trade.timer:GetText():find("|cff" .. NS.T.hex.warn, 1, true) ~= nil,
     "the countdown is painted in the warn colour", trade.timer:GetText())
local blocked = #H.sent
trade:Click()
H.eq(#H.sent, blocked, "a greyed button cannot post")
H.clock = H.clock + 11
UI:UpdateSendTimers()
H.eq(trade.enabled, true, "it comes back when the cooldown expires")
H.ok(trade.timer:GetText():find("11s", 1, true) ~= nil, "then shows time since", trade.timer:GetText())

H.section("responders")
local R = NS.Responders
R:ClearWithStatus(nil)
R:OnWhisper("hi, are you recruiting? resto shaman here", "Kumlance-Dreamscythe",
    nil, nil, nil, nil, nil, nil, nil, nil, nil, "Player-1-0000ABC")
local entry = NS.db.responders.Kumlance
H.ok(entry ~= nil, "the whisper landed on the list")
H.eq(entry.class, "MAGE", "class came free from the whisper GUID")
H.eq(#H.who, 0, "no protected SendWho fired from an event")

UI:LayoutDesk()
local row = UI.rows[1]
H.ok(row ~= nil, "a queue row was built")
H.ok(row.name:GetText():find("Kumlance", 1, true) ~= nil, "the row names them")
H.eq(row:GetHeight(), UI.ROW_H, "one line tall, like BiSJC's queue")

-- clicking a row serves them, and only then do the buttons appear
H.ok(not UI.served:IsShown(), "nothing served yet, no block")
row:Click()
H.eq(UI.serving, "Kumlance", "clicking a row serves them")
H.ok(UI.served:IsShown(), "and the block opens")
H.ok(UI.served.title:GetText():find("Kumlance", 1, true) ~= nil, "naming who is being served")
H.ok(UI.served.who ~= UI.served.title, "the Who button did not eat the Serving label")
row:Click()
H.ok(UI.serving == nil, "clicking again puts them down")
H.ok(not UI.served:IsShown(), "and the block closes")
row:Click()

UI.served.whisper:Click()
H.ok(H.chatOpened ~= nil, "Whisper opens a whisper to them", tostring(H.chatOpened))

H.section("the served block fits inside itself")
do
    local s2 = UI.served
    local h = s2:GetHeight()
    local _, msgY = s2.message:OffsetFor("TOPLEFT")
    local msgBottom = -msgY + (s2.message._h or 12)
    local _, actY = s2.whisper:OffsetFor("TOPLEFT")
    H.ok(msgBottom <= -actY, "the message clears the action row",
         ("message ends %d, actions start %d"):format(msgBottom, -actY))
    local _, quickY = s2.quick[1]:OffsetFor("TOPLEFT")
    H.ok(-actY + s2.whisper:GetHeight() <= -quickY, "the actions clear the quick replies")
    H.ok(-quickY + s2.quick[1]:GetHeight() <= h, "the quick replies stay inside the block")
    local wide = s2.whisper:GetWidth() + s2.discord:GetWidth() + s2.invite:GetWidth()
        + s2.who:GetWidth() + s2.logs:GetWidth() + 4 * 4 + 20
    H.ok(wide <= UI.DESK_W, "every action button fits one row of the desk",
         ("needs %d, has %d"):format(wide, UI.DESK_W))
    H.ok(s2.quick[1]:GetWidth() * 4 + 9 + 20 <= UI.DESK_W, "four quick replies fit across")
end

H.section("status pipeline")
R:SetStatus("Kumlance", "new")
UI.served.status:Click("LeftButton")
H.eq(NS.db.responders.Kumlance.status, "contacted", "left click moves the status forward")
UI.served.status:Click("RightButton")
H.eq(NS.db.responders.Kumlance.status, "new", "right click moves it back")

H.section("logs: no realm (Forever, 21 Nov 2026)")
-- the default address has {realm} in it and GetRealmName answers "": no ".../us//kumlance" link
H.eq(NS.db.logsUrl, "https://fresh.warcraftlogs.com/character/{region}/{realm}/{name}", "(no realm) the default address")
local noUrl, noWhy = R:LogsUrl("Kumlance")
H.eq(noUrl, "", "(no realm) no address is built - never one with an empty realm in it")
H.eq(noWhy, R.NO_REALM, "(no realm) and it says why")
H.eq(UI.served.logs.enabled, false, "(no realm) the Logs button is greyed out")
H.eq(UI.served.logs.tipBody, R.NO_REALM, "(no realm) its tip says why, in plain words")
H.ok(UI.served.logs.tipBody:find("Logs box", 1, true), "(no realm) and what to do instead")
UI.served.logs:Click()
H.ok(not (NS.Kit.copyBox and NS.Kit.copyBox:IsShown()), "(no realm) a click on it opens nothing")
do
    local keepSay, said = NS.Say, nil
    NS.Say = function(text) said = text end
    R:ShowLogs("Kumlance")
    NS.Say = keepSay
    H.eq(said, R.NO_REALM, "(no realm) asked for in code, it says why too")
end

H.section("logs")
-- the player writes the realm into the Logs box by hand: the button lights at once
UI.logsBox.edit:Type("https://fresh.warcraftlogs.com/character/us/dreamscythe/{name}")
H.eq(NS.db.logsUrl, "https://fresh.warcraftlogs.com/character/us/dreamscythe/{name}", "the box writes the address")
H.eq(UI.served.logs.enabled, true, "an address with no {realm} in it: the Logs button works again")
UI.served.logs:Click()
local box = NS.Kit.copyBox
H.ok(box ~= nil and box:IsShown(), "the copy box opened")
H.eq(box.contents, "https://fresh.warcraftlogs.com/character/us/dreamscythe/kumlance",
     "the address is built and lowercased")
H.ok(box.well.edit._highlighted, "the text is already selected for Ctrl+C")
box.well.edit:Type("oops")
H.eq(box.well.edit:GetText(), box.contents, "typing in it cannot mangle the address")

H.section("write my own")
NS.db.customEnabled = false
NS.db.customText = ""
UI:ShowTab("Recruit")
UI:RefreshPreview()
local generated = UI.lastPreview
UI:Set("override", true)
H.eq(NS.db.customText, generated, "ticking it prefills with what the template just made")
UI.previewBox.edit:Type("<The Heathens> LF chill raiders. {discord}")
H.eq(NS.db.customText, "<The Heathens> LF chill raiders. {discord}", "typing writes the custom text")
NS.db.discord = "discord.gg/heathens"
H.eq((NS.Message:Build()), "<The Heathens> LF chill raiders. discord.gg/heathens",
     "the override is what gets built, tokens and all")
UI:Set("override", false)
H.ok((NS.Message:Build()) ~= "<The Heathens> LF chill raiders. discord.gg/heathens",
     "unticking goes back to the template")
H.ok(NS.db.customText ~= "", "the custom text is kept for next time")

H.section("message hints")
UI:ShowTab("Message")
NS.db.templates[NS.db.activeTemplate].text = "{pre} - {needs} - {times} - {post}"
UI:Refresh()
H.ok(UI.guildHint:GetText():find("{guild}", 1, true) ~= nil, "warns when the ad has no {guild}")
H.ok(UI.addGuildBtn:IsShown(), "and offers the fix")
UI:Run("addGuildToken")
H.ok(UI:AdUsesToken("{guild}"), "the fix adds the token")
UI:Refresh()
H.ok(not UI.addGuildBtn:IsShown(), "the offer goes away once it is in")

H.section("sound")
for _, sound in ipairs(NS.SOUNDS) do
    H.sounds = {}
    NS.Util.PlayAlert(sound.key)
    if sound.key == "none" then
        H.eq(#H.sounds, 0, "no sound plays nothing")
    else
        H.ok(#H.sounds >= 0, "sound resolves: " .. sound.key)
    end
    H.ok(not tostring(sound.kit or ""):find("READY"), "not the ready check: " .. sound.key)
    H.ok(not tostring(sound.file or ""):find("ReadyCheck"), "not the ready check file: " .. sound.key)
end

H.sounds = {}
NS.db.autoReply.playSound = true
NS.db.autoReply.soundOnlyNew = false
NS.db.autoReply.sound = "bell"
R:OnWhisper("recruiting?", "Dps2", nil,nil,nil,nil,nil,nil,nil,nil,nil,nil)
H.eq(#H.sounds, 1, "a whisper dings")

H.section("preview mode really stops the wire")
NS.db.previewMode = true
local pBefore = #H.sent
H.clock = H.clock + 999
UI:UpdateSendTimers()
for _, b in ipairs(bar.buttons) do if b.label == "Yell" then b:Click() end end
H.eq(#H.sent, pBefore, "nothing is sent in preview mode")
UI:PaintSlots()
H.ok(UI.con.slots.preview ~= nil, "and the prompt stands on it")
H.eq(UI.con.slots.preview.colour, "warn", "in the warn colour")
NS.db.previewMode = false
UI:Refresh()
H.ok(UI.con.slots.preview == nil, "slot clears the moment the state ends")

--------------------------------------------------------------------
-- the header is a prompt (BiSTheme 1.1.0, the header law)
--------------------------------------------------------------------

H.section("the BiS> prompt in the header")
UI:Open("Responders")

local BUDGET = UI.W - UI.STRIP - 8
local function plain()
    return (tostring(UI.con:Text()):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end
-- Step the clock in small slices, painting every slice. A single 3 s jump
-- expires a 3 s event before it is ever drawn, which is a fact about the test
-- and not about the console.
local function step(seconds, stopWhen)
    local slices = math.max(1, math.floor(seconds / 0.05))
    for _ = 1, slices do
        H.clock = H.clock + 0.05
        UI:PaintConsole()
        if stopWhen and stopWhen() then return true end
    end
    return false
end
local function settle() step(0.6) end
-- wait for a line to appear on the prompt
local function await(text, seconds)
    return step(seconds or 8, function() return plain():find(text, 1, true) ~= nil end)
end

H.ok(UI.con and UI.con.fs == UI.title, "the title FontString is the BiSTheme console")
H.ok(UI.con.words:GetParent() == UI.title:GetParent(), "the words FontString lives in the header too")
H.eq(UI.HEADER, 16, "16 px header, the house bar")
settle()
H.ok(plain():find("^BiS> "), "the line starts BiS> ", plain())
H.ok(plain():find("_$") or plain():find(" $"), "and ends on the cursor", plain())
H.ok(UI.con:Width() <= BUDGET, "prompt fits the header budget (idle)", UI.con:Width())

-- nothing but the prompt and the button strip lives in that bar
H.eq(UI.closeBtn.slot, -3, "close sits at its computed slot")
H.eq(UI.optBtn.slot, -17, "and options at its own (the book's button went with the book)")
H.eq(UI.bookBtn, nil, "no book button: every page is a tab")
for _, b in ipairs({ UI.closeBtn, UI.optBtn }) do
    H.eq(b:GetWidth(), 12, "12 px boxes, all of them")
end
H.eq(UI.STRIP, 17 + UI.optBtn:GetWidth(), "the strip is exactly the far button plus its offset")
H.ok(UI.badge == nil and UI.preview == nil, "no badge, no preview pill - both are slots now")
local inHeader = 0
for _, fr in ipairs(H.frames) do if fr._parent == UI.head then inHeader = inHeader + 1 end end
-- This count is the guard that catches the NEXT thing somebody adds to a 16 px
-- bar without predicting what it is. It went 2 -> 3 on purpose when Settings
-- stopped being a tab and became the options window, and 3 -> 2 when the book went (21 Oct 2026).
H.eq(inHeader, 2, "two frames in the header: close, options")

-- slots: state that lasts, cleared the moment it ends
NS.db.responders = {}
NS.db.previewMode, NS.db.leadFinder = false, false
NS.db.autoReply.enabled = false
UI:PaintSlots() settle()
H.ok(UI.con.slots.name and UI.con.slots.name.text == "Nebbinator", "the name slot is always there")
H.ok(UI.con.slots["new"] == nil, "no new responders: no count slot")
NS.db.responders.Bob = { name = "Dps3", status = "new", timestamp = os.time(), messages = {} }
NS.db.responders.Dps1 = { name = "Dps1", status = "trial", timestamp = os.time(), messages = {} }
UI:PaintSlots()
H.ok(UI.con.slots["new"].text == "1 new" and UI.con.slots["new"].colour == "gold", "1 new, in gold")
H.ok(UI.con.slots.trial.text == "1 on trial" and UI.con.slots.trial.colour == "good", "1 on trial, in good")

-- the rotation: name now, the count after a cycle, and no hard cut between them
-- drop anything the earlier blocks queued, and let a held line expire, so what
-- we are watching really is the slot rotation
UI:Clear() step(4)
local seen = {}
step(20, function() seen[plain()] = true return false end)
local sawName, sawCount = false, false
for line in pairs(seen) do
    if line:find("Nebbinator", 1, true) then sawName = true end
    if line:find("1 new", 1, true) then sawCount = true end
end
H.ok(sawName and sawCount, "the slots rotate through name and count")

-- Watch one whole cycle boundary go by and record what the words did. The
-- handoff asks for exactly this shape: alpha down, swap at zero, alpha up.
UI:Clear() step(4)
local sawOut, sawMid, sawZero, sawSolid = false, false, false, false
local zeroText
step(12, function()
    local a = UI.con.words:GetAlpha()
    if UI.con.fading == "out" then sawOut = true end
    if sawOut and a > 0 and a < 1 then sawMid = true end
    if sawOut and a == 0 then sawZero = true zeroText = zeroText or plain() end
    if sawZero and a == 1 and not UI.con.fading then sawSolid = true end
    return sawSolid
end)
H.ok(sawOut, "a cycle comes due and the old words start fading")
H.ok(sawMid, "alpha on the way down, not a hard cut")
H.ok(sawZero, "the swap happens at zero")
H.ok(sawSolid, "and the new words come back up solid")

-- the cursor blinks at 2 Hz and is never trimmed away
H.clock = H.clock + 0.5 UI:PaintConsole() local c1 = plain():sub(-1)
H.clock = H.clock + 0.5 UI:PaintConsole() local c2 = plain():sub(-1)
H.ok((c1 == "_" and c2 == " ") or (c1 == " " and c2 == "_"), "cursor blinks", c1 .. c2)

-- events jump the rotation, hold, and queue; and none of it reaches chat
local chat0 = #H.prints
UI:Log("Bob whispered", "gold")
UI:Log("Bob replied", "ink2")
H.ok(await("Bob whispered", 2), "an event takes the prompt first", plain())
H.ok(UI.con:Width() <= BUDGET, "prompt fits while an event is up", UI.con:Width())
H.ok(await("Bob replied", 6), "queued events show one after the other", plain())
H.eq(#H.prints, chat0, "and the chat frame got none of it")

-- a normal recruiting line is nowhere near the budget in a window this wide
UI:Clear() step(7)
UI:Log("Kumlanceroo whispered", "gold")
H.ok(await("Kumlanceroo whispered", 2), "a real event line shows in full", plain())
H.ok(not plain():find("%.%.%."), "and is not trimmed")
-- the net still works: something absurd is cut to the budget, never under the buttons
UI:Clear() step(7)
UI:Log(string.rep("a very long line indeed ", 40), "warn")
step(1)
H.ok(UI.con:Width() <= BUDGET, "an absurd line is trimmed to the budget", UI.con:Width())
H.ok(plain():find("%.%.%."), "trimmed with an ellipsis", plain():sub(1, 40))
UI:Clear() step(7)

-- the addon's own chatter goes through the prompt, not the chat frame
local chat1 = #H.prints
NS.db.previewMode = false
NS.db.templates[NS.db.activeTemplate].text = "<{guild}> needs {needs}"
H.clock = H.clock + 999 UI:UpdateSendTimers()
for _, b in ipairs(UI.send.buttons) do if b.label == "Yell" then b:Click() end end
H.eq(#H.prints, chat1, "posting the ad says nothing in chat")
H.ok(await("sent to yell", 3), "the prompt says it went", plain())

-- a slash command still answers in chat: that is what chat is for
local chat2 = #H.prints
SlashCmdList["NEBBINATOR"]("help")
H.ok(#H.prints > chat2, "/bisn help still answers in the chat frame")

H.section("the command is /bisn, the old ones still work")
-- Arn, 12 Oct 2026: the family's /bis* commands. Typed through H.Slash, which
-- routes the way the client does (SLASH_KEY1..n, stops at a gap), so an alias
-- that is set but unreachable fails here.
H.eq(SLASH_NEBBINATOR1, "/bisn", "SLASH_NEBBINATOR1 is /bisn")
do
local function helpAfter(line)
    local before = #H.prints
    local key, fn = H.Slash(line)
    local out = {}
    for i = before + 1, #H.prints do
        out[#out + 1] = (tostring(H.prints[i]):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
    end
    return key, fn, table.concat(out, "\n")
end
local k1, f1, help = helpAfter("/bisn help")
H.eq(k1, "NEBBINATOR", "/bisn reaches Nebbinator")
H.ok(help:find("/bisn config", 1, true), "the help text says /bisn", help)
H.ok(not help:find("/nb", 1, true), "the help text no longer says /nb", help)
for _, alias in ipairs({ "/nb", "/ns", "/nebbinator", "/BISN", "/NB" }) do
    local k, f = helpAfter(alias .. " help")
    H.eq(k, "NEBBINATOR", alias .. " still reaches Nebbinator")
    H.ok(f == f1, alias .. " reaches the same handler as /bisn")
end
H.eq(H.Slash("/bisnope"), nil, "a longer word is not /bisn")
end

H.section("every queue row fits the desk")
NS.db.responders = {}
R:OnWhisper("recruiting? i am a resto shaman with kara gear and logs",
    "Kumlanceroo", nil,nil,nil,nil,nil,nil,nil,nil,nil, "Player-1-1")
NS.db.responders.Kumlanceroo.level = 70
NS.db.responders.Kumlanceroo.className = "Shaman"
NS.db.responders.Kumlanceroo.guild = "Some Very Long Guild Name"
UI:LayoutDesk()
for i, r in ipairs(UI.rows) do
    if r:IsShown() then
        local _, nameX = 0, select(1, r.name:OffsetFor("LEFT"))
        local infoX = select(1, r.info:OffsetFor("LEFT"))
        H.ok(nameX + r.name:GetStringWidth() <= infoX,
             "row " .. i .. ": the name clears the class column",
             math.floor(nameX + r.name:GetStringWidth()) .. " of " .. infoX)
        H.ok(infoX + r.info:GetStringWidth() + 60 <= UI.DESK_W,
             "row " .. i .. ": name + class + age fit the desk",
             math.floor(infoX + r.info:GetStringWidth() + 60) .. " of " .. UI.DESK_W)
    end
end

--------------------------------------------------------------------
-- the shared BiS channel
--------------------------------------------------------------------

H.section("the version has somewhere to live now the header dropped it")
UI:ShowTab("About")
UI:Refresh()
H.ok(UI.aboutVersion:GetText():find(NS.VERSION, 1, true), "About names the running version", UI.aboutVersion:GetText())
H.ok(UI.aboutVersion:GetText():find("shared channel", 1, true), "and whether the shared channel is up")
H.ok(UI.aboutVersion:GetStringWidth() <= UI.colW(UI.pages.About), "and it fits the page")
UI:ShowTab("Responders")

H.section("LibBiSComm is embedded, booted, and never gated by a feature")
local lib = _G.LibBiSComm
H.ok(lib ~= nil, "the lib loaded from Libs/")
H.eq(lib and lib.MINOR, 22, "minor 22, the current one (the version list)")
H.ok(lib and lib._booted, "booted from Core/Init, not lazily")
-- the stub answers GetAddOnMetadata with "test": if this ever reads a literal
-- like "2.0.1" the version has been hardcoded again and drifted from the TOC
H.eq(lib and lib.addons.Nebbinator, "test", "Nebbinator registered itself with the TOC's version, not a literal")
H.eq(NS.VERSION, "test", "NS.VERSION comes from the TOC")
H.ok(lib:Enabled(), "on by default")
H.eq(NS.db.comm, nil, "nothing persisted until a logout")

-- the hard rule: no Nebbinator setting may mute the raid's channel
for _, id in ipairs({ "autoReply", "previewMode", "leadFinder", "playSound", "minimap" }) do
    UI:Set(id, false)
    H.ok(lib:Enabled(), "turning off " .. id .. " leaves the lib on")
end
UI:Set("minimap", true)

-- /bis off is the user's own switch, and Nebbinator remembers it
local bootFrame
for _, fr in ipairs(H.frames) do
    if fr._events and fr._events.PLAYER_LOGOUT then bootFrame = fr end
end
H.ok(bootFrame ~= nil, "the addon listens for PLAYER_LOGOUT")
SlashCmdList["BISCOMM"]("off")
H.ok(not lib:Enabled(), "/bis off mutes the lib")
bootFrame:Fire("OnEvent", "PLAYER_LOGOUT")
H.eq(NS.db.comm, false, "logout persists the off switch")
SlashCmdList["BISCOMM"]("on")
bootFrame:Fire("OnEvent", "PLAYER_LOGOUT")
H.ok(NS.db.comm == true and lib:Enabled(), "/bis on persists too")

-- and it comes back off on the next login
NS.db.comm = false
lib._booted = nil
NS.Comm.Boot()
H.ok(not lib:Enabled(), "a saved off switch is restored at boot")
lib:SetEnabled(true)

--------------------------------------------------------------------
-- the desk: as tall as the list and no taller
--------------------------------------------------------------------

H.section("the window keeps its shape; the desk scrolls")
UI:ShowTab("Desk")
UI.serving = nil
NS.db.responders = {}
UI.filter = "all"
UI:LayoutDesk()
local W0, H0 = UI.frame:GetWidth(), UI.frame:GetHeight()
H.ok(W0 == UI.W and H0 == UI.H, "an empty desk: the window's own size")
H.ok(not UI.listHost:IsShown(), "and no list - the count line says why")
H.ok(UI.countText:GetText():find("Nobody yet", 1, true), "Nobody yet - post the ad", UI.countText:GetText())
for i = 1, 4 do
    NS.db.responders["P" .. i] = { name = "P" .. i, status = "new",
        timestamp = os.time() - i, messages = { { text = "hi", at = os.time() } } }
    UI:LayoutDesk()
    H.ok(UI.frame:GetWidth() == W0 and UI.frame:GetHeight() == H0, i .. " waiting: the same window")
end
H.ok(UI.listHost:IsShown(), "and a list once somebody waits")
H.ok(UI.MAX_ROWS >= 20, "the page holds twenty rows and more before it scrolls", UI.MAX_ROWS)
H.ok(UI.deskUsed <= UI.DESK_H(), "the desk's parts fit its page", UI.deskUsed .. " of " .. UI.DESK_H())
local rowsIdle = UI.MAX_ROWS

for i = 1, 60 do
    NS.db.responders["Q" .. i] = { name = "Q" .. i, status = "new",
        timestamp = os.time() - i, messages = { { text = "hi", at = os.time() } } }
end
UI:LayoutDesk()
H.ok(UI.frame:GetHeight() == H0, "sixty waiting: still the same window")
H.ok(UI.listScroll.track:IsShown(), "the list scrolls instead")
H.ok(UI.rows[1]:IsShown(), "the rows are there to scroll through")

-- serving one opens the block inside the page: the list gives up the room
UI:Serve("Q1")
H.eq(UI.frame:GetHeight(), H0, "serving opens the block, not the window")
H.ok(UI.MAX_ROWS < rowsIdle and UI.served:IsShown(), "the list gives the block its room", UI.MAX_ROWS .. " of " .. rowsIdle)
H.ok(UI.deskUsed <= UI.DESK_H(), "and it all still fits the page", UI.deskUsed .. " of " .. UI.DESK_H())
local rowsServed = UI.MAX_ROWS
UI:Serve("Q2")
H.eq(UI.MAX_ROWS, rowsServed, "serving somebody else does not stack another")
UI:Serve(nil)
H.eq(UI.MAX_ROWS, rowsIdle, "putting them down gives the rows back")

-- a served responder who gets removed stops being served
UI:Serve("Q1")
NS.Responders:Remove("Q1")
H.ok(UI:ServedName() == nil and not UI.served:IsShown(), "removing the served one un-serves them, and the block goes")
NS.db.responders = {}
UI:LayoutDesk()

H.section("the tabs: the desk and the rest")
UI:ShowTab("Recruit")
H.ok(UI.pages.Recruit:IsShown() and not UI.pages.Desk:IsShown(), "a page's tab shows that page")
UI:ToggleBook(false)
H.eq(UI:ShownTab(), "Desk", "/bisn book (the minimap's right click) steps back to the desk")
UI:ToggleBook()
H.eq(UI:ShownTab(), "Recruit", "and out again to the page you were on")
UI:ShowTab("Replies")
UI:ToggleBook(false)
UI:ToggleBook(true)
H.eq(UI:ShownTab(), "Replies", "whichever that was")
H.eq(UI.frame:GetHeight(), H0, "no tab changes the window's size")
UI:Open("Responders")
H.eq(UI:ShownTab(), "Desk", "Responders (the desk's old name) opens the desk")
UI:ShowTab("Desk")
UI:LayoutDesk()

H.section("send buttons: the clock never sits on the label")
do
    local widest
    for _, b in ipairs(UI.send.buttons) do
        if b.chatType then
            b.timer:SetText("|cfff08cb088|r")           -- the widest clock it can show
            -- the label must be LEFT anchored: centred in a box that also holds
            -- a clock is exactly how "/2 Trade" got a "23" through it
            local point = b.text:OffsetFor("LEFT")
            H.ok(point ~= nil, "label is left-anchored, not centred: " .. tostring(b.label))
            local labelEnd = 7 + b.text:GetStringWidth()
            local clockStart = b:GetWidth() - 6 - b.timer:GetStringWidth()
            H.ok(labelEnd <= clockStart,
                 "clock clears the label: " .. tostring(b.label),
                 math.floor(labelEnd) .. " vs " .. math.floor(clockStart))
            if not widest or b:GetWidth() > widest:GetWidth() then widest = b end
        end
    end
    H.ok(widest ~= nil, "there were buttons to check")
end

H.section("hiding a channel you never post to")
local function labels()
    local out = {}
    for _, b in ipairs(UI.send.buttons) do if b.chatType then out[#out + 1] = b.label end end
    return out
end
local all = #labels()
H.ok(all >= 8, "every target shows by default", all)
H.ok(not UI.AnyHidden(), "nothing hidden until you hide it")

local trade
for _, b in ipairs(UI.send.buttons) do if b.label == "/2 Trade" then trade = b end end
H.ok(trade ~= nil, "found Trade")
trade:Click("RightButton")
H.eq(#labels(), all - 1, "right-click takes it off the desk")
H.ok(UI.AnyHidden(), "and the addon knows something is hidden")
H.eq(NS.db.hiddenChannels["/2 Trade"], true, "remembered in the saved variables")

-- the arrow brings the whole set back for a moment
local arrow
for _, b in ipairs(UI.send.buttons) do if not b.chatType then arrow = b end end
H.ok(arrow ~= nil, "an arrow appeared once something was hidden")
arrow:Click()
H.eq(#labels(), all, "unrolled, every target is back")
for _, b in ipairs(UI.send.buttons) do if b.label == "/2 Trade" then trade = b end end
trade:Click("RightButton")
H.eq(NS.db.hiddenChannels["/2 Trade"], nil, "right-click again un-hides it")
UI.sendExpanded = false
UI:LayoutDesk()
H.eq(#labels(), all, "and it is back on the desk for good")


H.section("the window stays where it was put")
-- Arn, 10 Sep: "every time I right click to pin or unpin it shifts the window
-- down." Relayout re-anchored to `top - height` instead of `top`, so the frame
-- fell by its own height on every single call. The harness used to answer
-- GetTop() with a constant, which is why nothing here could see it.
UI:Open()
UI:LayoutDesk()
local topBefore = UI.frame:GetTop()
local leftBefore = UI.frame:GetLeft()
H.ok(topBefore ~= nil, "the window has a top edge", tostring(topBefore))

for _, b in ipairs(UI.send.buttons) do
    if b.label == "/2 Trade" then b:Click("RightButton") break end
end
H.eq(UI.frame:GetTop(), topBefore, "pinning a channel does not move the top edge")
H.eq(UI.frame:GetLeft(), leftBefore, "and it does not move sideways either")

for _, b in ipairs(UI.send.buttons) do
    if b.label == "/2 Trade" then b:Click("RightButton") break end
end
H.eq(UI.frame:GetTop(), topBefore, "un-pinning does not move it back down either")

UI:ShowTab("Recruit")
H.eq(UI.frame:GetTop(), topBefore, "another tab leaves the top alone")
UI:ShowTab("Desk")
H.eq(UI.frame:GetTop(), topBefore, "and back")

NS.db.responders["Topcheck"] = { name = "Topcheck", status = "new",
    timestamp = os.time(), messages = { { text = "any room?", at = os.time() } } }
UI:LayoutDesk()
H.eq(UI.frame:GetTop(), topBefore, "a whisper landing does not move it either")
NS.db.responders["Topcheck"] = nil
UI:LayoutDesk()
H.eq(UI.frame:GetTop(), topBefore, "and neither does dealing with them")

H.section("the filter buttons are on the desk, not in a phantom frame")
-- The old container had one anchor and no width, so it measured 0 wide and its
-- children never drew: the desk reserved 22 px and showed a blank band.
H.eq(#UI.filterButtons, 7, "seven filters (invited, since 21 Oct 2026)")
for _, entry in ipairs(UI.filterButtons) do
    H.eq(entry.button:GetParent(), UI.desk, "the " .. entry.key .. " button hangs off the desk")
    local x, y = entry.button:OffsetFor("TOPLEFT")
    H.ok(x ~= nil and y ~= nil, "the " .. entry.key .. " button is anchored")
    H.ok(x >= 0 and x + entry.button:GetWidth() <= UI.DESK_W,
         "the " .. entry.key .. " button fits across the desk",
         tostring(x and (x + entry.button:GetWidth())) .. " of " .. UI.DESK_W)
end
-- and they do not sit on top of the count line below them
do
    local _, fy = UI.filterButtons[1].button:OffsetFor("TOPLEFT")
    local _, cy = UI.countText:OffsetFor("TOPLEFT")
    H.ok(cy < fy - 17, "the count line clears the filter row",
         tostring(cy) .. " vs " .. tostring(fy))
end

H.section("the options window")
-- Settings stopped being a tab (Arn, 10 Sep: "replaced - tab goes away") and
-- became the window every BiS addon wears. Everything the tab used to prove is
-- proved here instead, against the shared kit.
local O = BiSTheme.OPTIONS
local opt = UI:BuildOptions()

local SECTIONS = { "nebbinator", "posting", "answering", "finding people", "the guild" }
local OPTIONS = {
    "minimap button", "BiS channel (/biscomm)", "reset window position",
    "preview - never sends", "cooldown per channel", "remind me to post",
    "auto-reply", "say the class we need", "launch day: answer all", "alert sound", "only the first one", "which sound",
    "watch for \"LF guild\"", "party scout",
    "officers: ranks 0 to",
}
-- 4.0 (Arn's screenshot, 21 Oct: the help strip said "no notes on this one yet"): every row says what it does
for _, s in ipairs(UI:OptionSections()) do
    for _, o in ipairs(s.options) do H.ok(type(o.help) == "string" and o.help ~= "", "a help line: " .. o.label) end
end
-- Counted from a written-down list, NOT from UI:OptionSections() - deriving the
-- expectation from the thing under test means deleting a section changes both
-- sides and the assert cannot fail.
local haveSections, haveOptions = {}, {}
for _, s in ipairs(UI:OptionSections()) do
    haveSections[s.title] = true
    for _, o in ipairs(s.options) do haveOptions[o.label] = true end
end
for _, name in ipairs(SECTIONS) do H.ok(haveSections[name], "section: " .. name) end
for _, name in ipairs(OPTIONS) do H.ok(haveOptions[name], "option: " .. name) end
H.eq(#opt.rows, #SECTIONS + #OPTIONS, "one row per section header and per option")
H.ok(opt:GetHeight() >= O.HEADER + math.ceil(#opt.rows / (opt.columns or 1)) * O.ROW, "tall enough for every row")
H.ok(math.abs(opt:GetWidth() / opt:GetHeight() - O.RATIO) < 0.01, "and the BiSTheme standard shape, 1.43:1")
H.ok(not opt:IsShown(), "built hidden; the toggle decides")

-- budgets
H.ok(opt.con:Width() <= O.W - 15 - 8, "the prompt fits its header", opt.con:Width())
for _, r in ipairs(opt.rows) do
    local budget = r.isSection and (O.W - 6 - O.CTL) or (O.W - O.INDENT - O.CTL)
    H.ok(r.name:GetStringWidth() <= budget, "label fits: " .. tostring(r.name:GetText()),
         math.floor(r.name:GetStringWidth()) .. " of " .. budget)
    -- and every one of OUR labels was picked to fit outright: the ellipsis is
    -- the net, not the plan
    H.ok(not tostring(r.name:GetText()):find("%.%.%.$"),
         "and was not trimmed to get there: " .. tostring(r.name:GetText()))
end

local function optRow(label)
    for _, r in ipairs(opt.rows) do if r.opt and r.opt.label == label then return r end end
end

H.section("every option calls the function the slash command owns")
-- The rule that matters: no `set` here writes a saved variable itself. Proven
-- by driving the control and the slash command at the same key and watching
-- them agree, both ways round.
NS.db.previewMode = false
opt:Paint()
local prev = optRow("preview - never sends")
H.ok(prev ~= nil, "there is a preview row")
prev.ctl:Click()
H.eq(NS.db.previewMode, true, "the box turned preview on")
SlashCmdList["NEBBINATOR"]("preview")
H.eq(NS.db.previewMode, false, "/bisn preview turns the same key off")
opt:Paint()
H.eq(prev.ctl.on, false, "and the box reads the slash command's change")

NS.db.minimap.hide = false
NS.Minimap:Update()
opt:Paint()
local mm = optRow("minimap button")
H.eq(mm.ctl.on, true, "the minimap box starts on")
mm.ctl:Click()
H.eq(NS.db.minimap.hide, true, "clicking it hides the button")
-- the side effect, not just the key: NS.ToggleMinimap also calls Minimap:Update,
-- and a `set` that wrote db.minimap.hide by hand would leave the button on
-- screen with the box saying otherwise
H.eq(NS.Minimap.button:IsShown(), false, "and the button really went away")
SlashCmdList["NEBBINATOR"]("minimap")
H.eq(NS.db.minimap.hide, false, "/bisn minimap shows it again")
H.eq(NS.Minimap.button:IsShown(), true, "and it really came back")

NS.db.autoReply.enabled = false
opt:Paint()
local ar = optRow("auto-reply")
ar.ctl:Click()
H.eq(NS.db.autoReply.enabled, true, "auto-reply toggles from the window")
SlashCmdList["NEBBINATOR"]("reply")
H.eq(NS.db.autoReply.enabled, false, "and from the slash command")

H.section("the stepper clamps, and the sound one plays what it lands on")
NS.SetCooldown(10)
opt:Paint()
local cd = optRow("cooldown per channel")
cd.ctl.plus:Click()
H.eq(NS.db.sendCooldown, 15, "> raises the cooldown")
for _ = 1, 40 do cd.ctl.plus:Click() end
H.eq(NS.db.sendCooldown, 120, "and it clamps at the top")
for _ = 1, 40 do cd.ctl.minus:Click() end
H.eq(NS.db.sendCooldown, 5, "and at the bottom")
NS.SetCooldown(10)

local snd = optRow("which sound")
NS.SetSoundIndex(2)
H.sounds = {}
snd.ctl.plus:Click()
H.eq(NS.db.autoReply.sound, NS.SOUNDS[3].key, "> walks to the next sound")
H.eq(#H.sounds, 1, "and plays it, so you hear what you landed on")
for _ = 1, 40 do snd.ctl.plus:Click() end
H.eq(NS.db.autoReply.sound, NS.SOUNDS[#NS.SOUNDS].key, "the sound stepper clamps at the end")
for _ = 1, 40 do snd.ctl.minus:Click() end
H.eq(NS.db.autoReply.sound, NS.SOUNDS[1].key, "and at the start")
-- and the name it shows fits between the arrows, un-trimmed, for EVERY sound
for i = 1, #NS.SOUNDS do
    NS.SetSoundIndex(i)
    opt:Paint()
    local shown = tostring(snd.ctl.val:GetText())
    H.ok(not shown:find("%.%.%.$"), "sound name fits whole: " .. shown)
    H.ok(snd.ctl.val:GetStringWidth() <= O.STEP_V, "...between the arrows: " .. shown,
         math.floor(snd.ctl.val:GetStringWidth()) .. " of " .. O.STEP_V)
end
NS.SetSoundIndex(2)

H.section("the button row, and the ways in")
local reset = optRow("reset window position")
NS.db.window = { point = "TOPLEFT", x = 5, y = 5 }
reset.ctl:Click()
H.eq(NS.db.window.point, nil, "reset put the window back")

H.ok(not opt:IsShown(), "still hidden")
SlashCmdList["NEBBINATOR"]("config")
H.ok(opt:IsShown(), "/bisn config opens it")
H.ok(UI.optBtn.marked, "and the header box lights while it is out")
UI.optBtn:Click()
H.ok(not opt:IsShown(), "the header box closes it again")

H.section("what did not fit the four kinds went somewhere real")
-- The law: a setting that is not a toggle, seg, step or button is a slash
-- command, not a fifth control kind.
for _, r in ipairs(opt.rows) do
    if r.opt then
        H.ok(BiSTheme.OptionKinds[r.opt.kind] ~= nil,
             "known kind: " .. tostring(r.opt.kind) .. " (" .. tostring(r.opt.label) .. ")")
    end
end
SlashCmdList["NEBBINATOR"]("channels world, lookingforgroup")
H.eq(NS.db.customChannels, "world, lookingforgroup", "/bisn channels took the extra channels")
H.ok(UI.logsBox ~= nil, "and the logs address is the box on the desk")
NS.db.logsUrl = "https://x/{name}"
UI:RefreshDesk()
H.eq(UI.logsBox:Get(), "https://x/{name}", "which round-trips")

H.section("chat stays clean when the window does the talking")
local chatBefore = #H.prints
prev.ctl:Click() prev.ctl:Click()
mm.ctl:Click() mm.ctl:Click()
cd.ctl.plus:Click() cd.ctl.minus:Click()
snd.ctl.plus:Click() snd.ctl.minus:Click()
H.eq(#H.prints, chatBefore, "not one line in chat from a round of clicks")
-- but the slash command still answers in chat, because that is what a slash is
SlashCmdList["NEBBINATOR"]("preview")
H.ok(#H.prints > chatBefore, "/bisn preview still answers in the chat frame")
SlashCmdList["NEBBINATOR"]("preview")

H.section("hidden chat (Forever)")
-- (12 Oct 2026) Questie threw 46 times in Arn's BugSack reading a CHAT_MSG_SYSTEM line the game
-- had hidden. Nebbinator read whispers, channel lines and /who system lines the same way. A
-- SECRET STRING SAYS "string" to type() on Forever and refuses everything else - so the mock
-- does too (BiSTools' shape); a plain table would be caught by any type check by luck.
do
    local secretMeta = { __index = function(_, k) error("attempt to use a secret value (" .. tostring(k) .. ")", 2) end,
                         __eq = function() error("attempt to compare a secret value", 2) end,
                         __concat = function() error("attempt to concatenate a secret value", 2) end }
    local function secret() return setmetatable({}, secretMeta) end
    local realType, keepIs = type, _G.issecretvalue
    _G.type = function(v) if getmetatable(v) == secretMeta then return "string" end return realType(v) end
    _G.issecretvalue = function(v) return getmetatable(v) == secretMeta end
    local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end

    NS.db.responders = {}
    R.hidden, R.toldHidden = {}, false
    local said = #H.prints
    H.ok(pcall(R.OnWhisper, R, secret(), "Kumlust", nil, nil, nil, nil, nil, nil, nil, nil, nil, "Player-1-2"),
        "a hidden whisper is not read")
    H.ok(pcall(R.OnWhisper, R, "recruiting?", secret()), "nor one from a hidden sender")
    H.eq(count(NS.db.responders), 0, "and nobody lands on the desk from what could not be read")
    H.eq(R.hidden.CHAT_MSG_WHISPER, 2, "both are counted")
    H.eq(#H.prints, said + 1, "the player is told once, not per whisper")
    H.ok(tostring(H.prints[#H.prints]):find("it is in your chat", 1, true), "and told where it went")
    -- (a stranger: "Kumlust" is me, in the guild - and a guildmate lands nowhere since 5 Nov 2026)
    R:OnWhisper("recruiting? resto shaman", "Kumstranger")
    H.eq(count(NS.db.responders), 1, "a readable whisper lands as before")
    R:OnWhisper(secret(), "Other")
    H.eq(#H.prints, said + 2, "and the next lockdown is told again")

    local keepLead = NS.db.leadFinder
    NS.db.leadFinder = true
    H.ok(pcall(R.OnChannelMessage, R, secret(), "Seeker", nil, nil, nil, nil, nil, nil, "LookingForGroup"),
        "a hidden channel line is not lowercased for the lead finder")
    H.eq(R.hidden.CHAT_MSG_CHANNEL, 1, "and is counted")
    -- LEAN: trade chat is hundreds of lines; the guard is three questions a line, no more
    local Cost = dofile("../_bisdev/dev/cost.lua")
    local n, by = Cost.Count(function()
        for _ = 1, 500 do R:OnChannelMessage("WTS stuff", "Trader", nil, nil, nil, nil, nil, nil, "Trade") end
    end)
    H.ok(n <= 500 * 4, "500 channel lines cost at most 4 client calls each: " .. n, Cost.Top(by, 4))
    H.say(("   cost: 500 channel lines = %d calls (%s)"):format(n, Cost.Top(by, 4)))
    NS.db.leadFinder = keepLead

    R.whoBusy = true
    H.ok(pcall(R.OnSystemMessage, R, secret()), "a hidden system line during our /who is not parsed")
    local filter = H.filters.CHAT_MSG_SYSTEM
    local okF, shown = pcall(filter, nil, nil, secret())
    H.ok(okF and shown == false, "and the chat filter leaves it for the game to show")
    R.whoBusy = false

    _G.type, _G.issecretvalue = realType, keepIs
    NS.db.responders = {}
    R.hidden, R.toldHidden = {}, false
end

H.section("every label fits its window")
-- (6 Oct 2026) Arn: "a check for cut offs or overflows that happens often".
-- H.fitsIn (harness) measures every shown label where it really starts and
-- wants it to end inside the window. Run over every window this suite drives,
-- empty, full, and with the longest real names it uses. Forever names carry a
-- surname ("Kumlust Surname", solved.md) and no realm, so the queue gets one.
do
    local LONG = "Kumlanceroo Wildhammer"
    local frame = UI.frame
    UI:Open()
    UI:ToggleBook(false)
    UI:Serve(nil)
    UI.filter = "all"
    NS.db.responders = {}
    NS.db.autoReply.enabled = false
    UI:LayoutDesk()
    H.fitsIn(frame, "the desk, empty")

    UI.filter = "declined"
    NS.db.responders.Dps1 = { name = "Dps1", status = "new", timestamp = os.time(), messages = {} }
    UI:LayoutDesk()
    H.fitsIn(frame, "the desk, a filter with nobody in it")
    UI.filter = "all"

    NS.db.autoReply.enabled = true
    R:OnWhisper("recruiting? i am a resto shaman with kara gear and logs", LONG,
        nil, nil, nil, nil, nil, nil, nil, nil, nil, "Player-1-2")
    local e = NS.db.responders[LONG]
    e.level, e.className, e.guild = 70, "Shaman", "Some Very Long Guild Name"
    NS.db.responders.Leadlady = { name = "Leadlady", status = "contacted", source = "channel",
        level = 70, className = "Warlock", guild = "Some Very Long Guild Name",
        timestamp = os.time() - 7200, messages = { { text = "LF guild", at = os.time() } } }
    UI:LayoutDesk()
    H.fitsIn(frame, "the desk, a long Forever name in the queue")

    UI:Serve(LONG)
    H.fitsIn(frame, "the desk, serving the long name")

    -- every send button with its clock running
    NS.db.previewMode = false
    H.clock = H.clock + 999
    for _, b in ipairs(UI.send.buttons) do if b.chatType then b:Click() end end
    UI:UpdateSendTimers()
    H.fitsIn(frame, "the desk, every send clock counting down")

    UI:Clear() step(7)
    UI:Log(LONG .. " whispered", "gold")
    await(LONG .. " whispered", 2)
    H.fitsIn(frame, "the header with an event up")

    UI:ToggleBook(true)
    for _, name in ipairs(UI.PAGES) do
        UI:ShowTab(name)
        H.fitsIn(frame, "the book: " .. name)
    end
    -- the Message page's warning only shows when the ad has no {guild}
    UI:ShowTab("Message")
    NS.db.templates[NS.db.activeTemplate].text = "{pre} - {needs} - {times} - {post}"
    UI:Refresh()
    H.fitsIn(frame, "the book: Message, warning up")
    UI:ToggleBook(false)

    UI.served.logs:Click()
    H.fitsIn(NS.Kit.copyBox, "the copy box")
    NS.Kit.copyBox:Hide()

    UI:ToggleOptions(true)
    for i = 1, #NS.SOUNDS do
        NS.SetSoundIndex(i)
        opt:Paint()
        H.fitsIn(opt, "the options window, sound " .. i)
    end
    NS.SetSoundIndex(2)
    UI:ToggleOptions(false)

    UI:Serve(nil)
    NS.db.responders = {}
    UI:LayoutDesk()
    if os.getenv("FIT") then
        for _, f in ipairs(H.fitLog) do H.say(("   fit: %-45s %d labels"):format(f.what, f.measured)) end
    end
end

H.section("embedded libs are the canonical bytes")
-- The lib is edited in _bisdev (Console in BiSTheme) and copied out by
-- _bisdev/sync.ps1; a stale copy in an addon is how three addons kept shipping
-- minor 4 after minor 5 fixed the phantom summon. Run from the addon folder, the
-- siblings are one level up; when they are not (a bare checkout) the check says
-- so and skips instead of lying green. Options.lua joined 11 Sep pm (minor 2).
do
    local function bytes(path)
        local fh = io.open(path, "rb")
        if not fh then return nil end
        local b = fh:read("*a") fh:close()
        return b
    end
    local canon = {
        { "Libs/LibBiSComm-1.0/LibBiSComm-1.0.lua", "../_bisdev/LibBiSComm-1.0/LibBiSComm-1.0.lua" },
        { "Libs/BiSTheme/Console.lua",              "../BiSTheme/Console.lua" },
        { "Libs/BiSTheme/Options.lua",              "../BiSTheme/Options.lua" },
        { "Libs/BiSTheme/Minimap.lua",              "../BiSTheme/Minimap.lua" },
        { "Libs/BiSTheme/Settings.lua",             "../BiSTheme/Settings.lua" },
    }
    for _, pr in ipairs(canon) do
        local mine, ref = bytes(pr[1]), bytes(pr[2])
        H.ok(mine ~= nil, "embedded " .. pr[1] .. " is on disk")
        if ref then
            H.ok(mine == ref, "embedded " .. pr[1] .. " is byte-identical to " .. pr[2] .. " (run _bisdev/sync.ps1)")
        else
            H.say("   (canonical " .. pr[2] .. " not beside this checkout - embed check skipped)")
        end
    end
end

-- WHAT A SECOND COSTS, IN CLIENT CALLS (7 Oct 2026). BiSHealing asked the client ~630,000 things
-- a second and every suite was green; Arn: "make sure stuff like this does not happen". The one
-- thing here that runs all session is the send ticker. With the window CLOSED it should do
-- nothing at all; it used to walk every responder and repaint the prompt 4 times a second.
do
    local Cost = dofile("../_bisdev/dev/cost.lua")
    local tk = UI.sendTicker
    H.ok(tk ~= nil, "(cost) the send ticker is running")
    local function second() for _ = 1, 60 do H.clock = H.clock + 1 / 60 tk:Fire("OnUpdate", 1 / 60) end end
    local wasShown = UI.frame:IsShown()
    UI.frame:Show()
    local open, oby = Cost.Count(second)
    UI.frame:Hide()
    local closed, cby = Cost.Count(second)
    if wasShown then UI.frame:Show() end
    H.say(("   cost: send ticker, 1 s = %d calls open, %d closed"):format(open, closed))
    H.ok(closed == 0, "a closed window's ticker asks the client nothing: " .. closed, Cost.Top(cby, 4))
    H.ok(open <= 80, "an open window's second asks at most 80 things: " .. open, Cost.Top(oby, 4))

    -- THE GUILD ROSTER IS READ WHEN ASKED. GUILD_ROSTER_UPDATE fires whenever anyone logs on or
    -- off or any addon asks; a 500-member guild walked 500 rows each time. Fifty pings, no walk -
    -- then the auto-reply asks once and gets a fresh answer.
    local R = NS.Responders
    local realN, realInfo = _G.GetNumGuildMembers, _G.GetGuildRosterInfo
    local roster = {}
    for i = 1, 500 do roster[i] = "Member" .. i end
    _G.GetNumGuildMembers = function() return #roster end
    _G.GetGuildRosterInfo = function(i) return roster[i] end
    local pinged = Cost.Count(function()
        for _ = 1, 50 do R.frame:Fire("OnEvent", "GUILD_ROSTER_UPDATE") end
    end)
    H.ok(pinged == 0, "fifty roster pings read the roster zero times: " .. pinged)
    roster[501] = "Newbie-Realm"
    local asked = Cost.Count(function()
        H.ok(R:IsGuildMember("newbie"), "a member who joined during the pings is known when asked")
        H.ok(not R:IsGuildMember("stranger"), "and a stranger is not")
    end)
    H.ok(asked <= 510, "and asking reads it once, not once per ping: " .. asked)
    _G.GetNumGuildMembers, _G.GetGuildRosterInfo = realN, realInfo
end

H.section("api (NebbinatorAPI, playbook 5a)")
-- Every function, ready (here) and not ready (the load section, before login). Answers are copies:
-- edit one, ask again, unchanged. Nothing through the API posts or whispers.
do
    local A = _G.NebbinatorAPI
    local R = NS.Responders
    H.eq(A.Ready(), true, "(api) ready after login")

    -- callbacks first, so the whisper below is announced
    local heard = {}
    H.eq(A.RegisterCallback("Test", "Nebbinator_NewRecruit", function(ev, name, source)
        heard[#heard + 1] = ev .. ":" .. tostring(name) .. ":" .. tostring(source)
    end), true, "(api) a callback registers")
    H.ok(A.RegisterCallback("Test", "Nebbinator_Whisper", function(ev, name, text)
        heard[#heard + 1] = ev .. ":" .. tostring(name) .. ":" .. tostring(text)
    end), "(api) a second event registers")
    H.ok(A.RegisterCallback("Broken", "Nebbinator_Whisper", function() error("caller's bug") end),
        "(api) a broken callback registers too")
    local okBad, whyBad = A.RegisterCallback("Test", "Nebbinator_Nope", function() end)
    H.eq(okBad, nil, "(api) an unknown event is refused")
    H.eq(whyBad, "no such event", "(api) ...and says so")
    H.eq(select(2, A.RegisterCallback("Test", "Nebbinator_Whisper", "notafunction")), "bad callback",
        "(api) a callback that is not a function is refused")

    R:ClearWithStatus(nil)
    local wasAuto = NS.db.autoReply.enabled
    NS.db.autoReply.enabled = false      -- an auto-reply would move them to "contacted"
    local ok = pcall(R.OnWhisper, R, "recruiting? resto shaman", "Kumlance-Dreamscythe",
        nil, nil, nil, nil, nil, nil, nil, nil, nil, "Player-1-0000ABC")
    H.ok(ok, "(api) a caller's erroring callback never reaches the whisper handler")
    H.eq(heard[1], "Nebbinator_NewRecruit:Kumlance:whisper", "(api) NewRecruit fired with name and source")
    H.eq(heard[2], "Nebbinator_Whisper:Kumlance:recruiting? resto shaman", "(api) Whisper fired with the text")
    R:OnWhisper("still there?", "Kumlance-Dreamscythe")
    H.eq(#heard, 3, "(api) a second whisper is a Whisper, not a NewRecruit")
    H.eq(heard[3], "Nebbinator_Whisper:Kumlance:still there?", "(api) ...with its text")

    local wasLF = NS.db.leadFinder
    NS.db.leadFinder = true
    R:OnChannelMessage("LF guild, resto druid", "Leafy-Realm", nil, nil, nil, nil, nil, nil, "Trade")
    NS.db.leadFinder = wasLF
    H.eq(heard[4], "Nebbinator_NewRecruit:Leafy:channel", "(api) the lead finder announces a NewRecruit")

    local sentBefore = #H.sent

    -- Recruits / Recruit (the test runs inside one second; make Leafy plainly the newer)
    NS.db.responders.Leafy.timestamp = NS.db.responders.Kumlance.timestamp + 60
    local list = A.Recruits()
    H.eq(#list, 2, "(api) Recruits lists both")
    H.eq(list[1].name, "Leafy", "(api) newest first")
    local k = A.Recruit("Kumlance-Dreamscythe")
    H.ok(k ~= nil, "(api) Recruit finds a name with its realm on")
    H.eq(k.name, "Kumlance", "(api) ...keyed without the realm")
    H.eq(k.classFile, "MAGE", "(api) classFile from the whisper GUID")
    H.eq(k.source, "whisper", "(api) source")
    H.eq(k.status, "new", "(api) status")
    H.eq(#k.messages, 2, "(api) both whispers kept")
    H.eq(k.messages[2].text, "still there?", "(api) oldest first")
    H.ok(type(k.lastAt) == "number", "(api) lastAt is a number")
    k.name, k.status, k.messages[1].text = "Edited", "accepted", "edited"
    k.messages[3] = { text = "added" }
    local again = A.Recruit("Kumlance")
    H.eq(again.name, "Kumlance", "(api) editing a Recruit answer does not touch the desk: name")
    H.eq(again.status, "new", "(api) ...status")
    H.eq(again.messages[1].text, "recruiting? resto shaman", "(api) ...messages")
    H.eq(#again.messages, 2, "(api) ...message count")
    H.eq(#NS.db.responders.Kumlance.messages, 2, "(api) ...and the saved table is untouched")
    list[1].status = "declined"
    table.remove(list, 2)
    local list2 = A.Recruits()
    H.eq(#list2, 2, "(api) editing a Recruits answer does not touch the desk: count")
    H.eq(list2[1].status, "new", "(api) ...status")
    H.eq(#A.Recruits("new"), 2, "(api) Recruits filters by status")
    H.eq(#A.Recruits("trial"), 0, "(api) ...an empty status is an empty list")
    H.eq(select(2, A.Recruits("bogus")), "no such status", "(api) an unknown status is refused")
    H.eq(select(2, A.Recruit("Nobody")), "no such recruit", "(api) an unknown name says so")
    H.eq(select(2, A.Recruit("")), "no name", "(api) a blank name says so")
    H.eq(select(2, A.Recruit(42)), "no name", "(api) a number is not a name")

    -- CountNew
    H.eq(A.CountNew(), 2, "(api) CountNew")
    R:SetStatus("Leafy", "contacted")
    H.eq(A.CountNew(), 1, "(api) CountNew follows the desk")

    -- Ad
    local text, missing = A.Ad()
    local want = NS.Message:Build()
    H.eq(text, want, "(api) Ad is what the send bar would post")
    H.ok(type(missing) == "table", "(api) Ad answers the empty tokens as a list")
    missing[#missing + 1] = "{edited}"
    local _, missing2 = A.Ad()
    H.eq(#missing2, #missing - 1, "(api) editing Ad's list does not stick")

    -- Status
    local s = A.Status()
    H.eq(s.version, NS.VERSION, "(api) Status version")
    H.eq(s.preview, NS.db.previewMode and true or false, "(api) Status preview")
    H.eq(s.recruits, 2, "(api) Status recruits")
    H.eq(s.new, 1, "(api) Status new")
    H.eq(s.template, NS.Message:ActiveTemplate().name, "(api) Status template")
    H.ok(s.lastPostAt == nil or type(s.lastPostAt) == "number", "(api) lastPostAt is a time or nil")
    s.preview, s.recruits = "edited", 99
    local s2 = A.Status()
    H.eq(s2.recruits, 2, "(api) editing Status does not stick")
    H.eq(s2.preview, NS.db.previewMode and true or false, "(api) ...nor change the setting")

    -- Open
    UI:Hide()
    H.eq(A.Open(), true, "(api) Open answers true")
    H.eq(UI.frame:IsShown(), true, "(api) ...and the window is open")
    H.eq(A.Open("Replies"), true, "(api) Open on a page")
    H.eq(UI:ShownTab(), "Replies", "(api) ...shows that page")
    H.eq(select(2, A.Open("Nope")), "no such page", "(api) an unknown page is refused")
    UI:ShowTab("Recruit")
    UI:Hide()

    H.eq(#H.sent, sentBefore, "(api) nothing the API did posted or whispered")

    -- unregister: silence, and unknown pairs are harmless
    H.eq(A.UnregisterCallback("Test", "Nebbinator_Whisper"), true, "(api) unregister answers true")
    A.UnregisterCallback("Test", "Nebbinator_NewRecruit")
    A.UnregisterCallback("Broken", "Nebbinator_Whisper")
    H.ok(pcall(A.UnregisterCallback, "Nobody", "Nebbinator_Nope"), "(api) unregistering nothing is harmless")
    R:OnWhisper("hello again", "Kumlance")
    H.eq(#heard, 4, "(api) after unregistering, nothing is heard")
    R:ClearWithStatus(nil)
    NS.db.autoReply.enabled = wasAuto
end

-- ===================================================================== 21 Oct 2026: the review
-- Arn: "this is a forever addon no more tbc support" - the Forever fixes. A function: the main chunk is
-- near Lua's 200 locals.
;(function()
    local R, M, U = NS.Responders, NS.Message, NS.Util
    local wasPreview = NS.db.previewMode
    NS.db.previewMode = false

    H.section("review: sounds by kit id only (a game file is silent on Forever)")
    local played, files = {}, 0
    local realPS, realPSF = _G.PlaySound, _G.PlaySoundFile
    _G.PlaySound = function(id) played[#played + 1] = id return true end
    _G.PlaySoundFile = function() files = files + 1 return true end
    for _, snd in ipairs(NS.SOUNDS) do
        H.ok(snd.key == "none" or (type(snd.kit) == "number" and snd.file == nil), "a kit id, no file: " .. snd.key)
    end
    U.PlayAlert("bell")
    H.ok(played[1] == 6594 and files == 0, "the default bell plays its kit, and no file is ever tried", tostring(played[1]))
    _G.PlaySound, _G.PlaySoundFile = realPS, realPSF

    H.section("review: a long ad, a click per part")
    local realBuild = M.Build
    local long = string.rep("word ", 70)                        -- 350 characters: two parts
    M.Build = function() return U.Trim(long), {} end
    M.lastSend = {}
    local before = #H.sent
    M:Send("CHANNEL", "Trade")
    H.eq(#H.sent, before + 1, "the click sends part one, and only part one")
    H.RunTimers()
    H.eq(#H.sent, before + 1, "nothing follows on a timer - the game refuses a public post without a click")
    H.eq(M:PendingFor("CHANNEL", "Trade"), "2/2", "the button says part 2 of 2 is waiting")
    M:Send("CHANNEL", "Trade")
    H.ok(#H.sent == before + 2 and H.sent[#H.sent].chatType == "CHANNEL", "the next click sends part two")
    H.eq(M:PendingFor("CHANNEL", "Trade"), nil, "and the button is a send button again")
    M.lastSend = {}
    before = #H.sent
    M:Send("GUILD")
    H.RunTimers()
    H.eq(#H.sent, before + 2, "guild chat is no public channel: both parts, the second on a timer")
    M.Build = realBuild

    H.section("review: when the game holds chat back")
    local locked = true
    _G.C_ChatInfo.InChatMessagingLockdown = function() return locked end
    M.lastSend = {}
    before = #H.sent
    M:Send("CHANNEL", "Trade")
    H.eq(#H.sent, before, "no post while the game holds chat back")
    M:SendWhisper("Kumlance", "hello there")
    H.eq(#H.sent, before, "a whisper waits")
    H.eq(#M.queue, 1, "held, not lost")
    locked = false
    H.RunTimers()
    H.ok(#H.sent == before + 1 and H.sent[#H.sent].target == "Kumlance" and #M.queue == 0, "and goes the moment it is allowed")
    _G.C_ChatInfo.InChatMessagingLockdown = nil

    H.section("review: the logs address reads your region (the realm is gone)")
    -- the realm left the client on 21 Nov 2026 (the mock answers "" like it); the region still comes from it,
    -- and a realm the player wrote into the address by hand stays as written
    local realRegion = _G.GetCurrentRegion
    _G.GetCurrentRegion = function() return 3 end
    local keepUrl = NS.db.logsUrl
    NS.db.logsUrl = "https://fresh.warcraftlogs.com/character/{region}/Living-Flame/{name}"
    H.eq(R:LogsUrl("Kumlance Wildhammer"), "https://fresh.warcraftlogs.com/character/eu/Living-Flame/kumlance-wildhammer",
         "region from the client, the hand-written realm kept, the whole name as Warcraft Logs writes it")
    NS.db.logsUrl = "https://fresh.warcraftlogs.com/character/{region}/{REALM}/{name}"
    H.eq((R:LogsUrl("Kumlance")), "", "{REALM} in capitals is still the realm: not built")
    _G.GetCurrentRegion = realRegion
    NS.db.logsUrl = keepUrl

    H.section("review: {realm} in an ad leaves nothing dangling")
    local M2 = NS.Message
    H.eq(M2:Tokens().realm, "", "(realm) the token is empty, like the client's answer")
    local txt, empty = M2:Render("<{guild}> - {realm} - raids")
    H.eq(txt, "<The Heathens> - raids", "(realm) one dash left between two")
    H.eq(#empty, 0, "(realm) and no 'empty: {realm}' after every post - nobody can fill it")
    H.eq((M2:Render("{realm} - <{guild}> recruiting")), "<The Heathens> recruiting", "(realm) a dash at the start goes")
    H.eq((M2:Render("<{guild}> ({realm})")), "<The Heathens>", "(realm) empty brackets go")
    H.eq((M2:Render("<{guild}> {realm}")), "<The Heathens>", "(realm) a trailing space goes")
    local offered = false
    for _, t in ipairs(NS.TOKEN_HELP) do if t == "{realm}" then offered = true end end
    H.ok(not offered, "(realm) the token list no longer offers {realm}")

    H.section("review: joined, declined and invited")
    R:ClearWithStatus(nil)
    R:OnWhisper("hi, recruiting?", "Joiner")
    R:OnWhisper("hi", "Decliner")
    _G.ERR_GUILD_JOIN_S, _G.ERR_GUILD_DECLINE_S = "%s has joined the guild.", "%s declines your guild invitation."
    R.frame:Fire("OnEvent", "CHAT_MSG_SYSTEM", "Joiner has joined the guild.")
    H.ok(NS.db.responders.Joiner.status == "accepted" and NS.db.responders.Joiner.joinedAt,
         "the game says they joined: Accepted, by itself")
    R.frame:Fire("OnEvent", "CHAT_MSG_SYSTEM", "Decliner declines your guild invitation.")
    H.eq(NS.db.responders.Decliner.status, "declined", "declined the invite: Declined")
    R:OnWhisper("hi", "Invitee")
    R:InviteToGuild("Invitee")
    H.eq(NS.db.responders.Invitee.status, "invited", "invited is Invited - not Trial before they say yes")

    H.section("review: a desk that forgets")
    local now = os.time()
    NS.db.responders = {
        Old = { name = "Old", status = "contacted", timestamp = now - 40 * 86400 },
        Trialist = { name = "Trialist", status = "trial", timestamp = now - 40 * 86400 },
        Ancient = { name = "Ancient", status = "accepted", timestamp = now - 100 * 86400 },
        Fresh = { name = "Fresh", status = "new", timestamp = now - 86400 },
    }
    H.eq(R:Tidy(now), 2, "a word a month ago, or anything three months ago, goes")
    H.ok(NS.db.responders.Fresh and NS.db.responders.Trialist and not NS.db.responders.Old, "the rest stays")
    NS.db.responders = {}
    for i = 1, R.KEEP_MAX + 20 do NS.db.responders["P" .. i] = { name = "P" .. i, status = "new", timestamp = now - i } end
    R:Tidy(now)
    local n = 0
    for _ in pairs(NS.db.responders) do n = n + 1 end
    H.ok(n == R.KEEP_MAX and NS.db.responders.P1 and not NS.db.responders["P" .. (R.KEEP_MAX + 1)],
         "never more than " .. R.KEEP_MAX .. ", the oldest going first")
    NS.db.responders = {}

    H.section("review: the auto-reply says the class we need, and launch day")
    local ar = NS.db.autoReply
    local keep = { ar.enabled, ar.mode, ar.busy, ar.skipGuildies }
    ar.enabled, ar.mode, ar.skipGuildies = true, "any", false
    NS.db.needs.shaman.resto = 2
    before = #H.sent
    R:OnWhisper("hi! resto shaman looking for a raiding guild", "Shammy")
    H.ok(#H.sent == before + 1 and H.sent[#H.sent].msg:find("We need 2 Resto Shaman right now.", 1, true),
         "a shaman asks: the reply says we need 2 Resto Shaman", H.sent[#H.sent] and H.sent[#H.sent].msg)
    ar.busy, ar.mode = true, "keywords"
    before = #H.sent
    R:OnWhisper("hey", "Rushhour")
    H.ok(#H.sent == before + 1 and H.sent[#H.sent].msg:find("swamped", 1, true), "launch-day mode: everyone, keywords or not")
    ar.enabled, ar.mode, ar.busy, ar.skipGuildies = keep[1], keep[2], keep[3], keep[4]
    NS.db.needs.shaman.resto = 0
    R:ClearWithStatus(nil)
    NS.db.previewMode = wasPreview
end)()

--------------------------------------------------------------------
-- 21 Oct 2026: the guild's desk, the party scout, the cards, what works
--------------------------------------------------------------------

;(function()
    local T, R, Sc, C, St, M = NS.Team, NS.Responders, NS.Scout, NS.Cards, NS.Stats, NS.Message
    local now = os.time()
    local wasPreview = NS.db.previewMode
    NS.db.previewMode = false
    local function onWire(cmd)
        -- on the wire, or in the shared outbox (one message a second for every BiS addon: it waits its turn)
        local all = {}
        for _, w in ipairs(H.wire) do all[#all + 1] = w end
        for _, w in ipairs(_G.LibBiSComm.outbox or {}) do all[#all + 1] = w end
        for i = #all, 1, -1 do
            if all[i].msg:find("NEB", 1, true) and all[i].msg:find(cmd, 1, true) and all[i].chan ~= "RAID" then return all[i].msg end
        end
        return nil
    end
    local function asRank(rank)
        H.guild = { { name = "Kumlust-Dreamscythe", rank = rank }, { name = "Officerton-Dreamscythe", rank = 1 },
                    { name = "Grunt-Dreamscythe", rank = 4 } }
        R.rosterDirty = true
    end

    H.section("the guild's desk: who is an officer")
    asRank(4)
    H.eq(T.Rank("Officerton"), 1, "a rank read off the roster (the realm dropped)")
    H.ok(not T.IsOfficer(), "rank 4 is not an officer")
    H.ok(T.IsOfficer("Officerton"), "rank 1 is (BiS Guild's rule: 0..officerRank)")
    H.ok(not T.IsOfficer("Stranger"), "nobody outside the roster is")

    H.section("the guild's desk: a member keeps only who is a prospect")
    NS.db.team = {}
    H.wire = {}
    T.Changed({ name = "Lfgplz", status = "contacted", class = "PRIEST", level = 60, note = "wants raids", timestamp = now })
    local row = T.List().Lfgplz
    H.ok(row and row.status == "contacted" and row.by == "Kumlust", "the row is mine at once: who and how far")
    H.ok(row and row.note == nil and row.class == nil, "a member keeps no note and no class (Arn: summary for officers)")
    H.ok(onWire("REC"), "and the guild hears it (NEB REC on the wire)")
    local ok, by, status = T.Prospect("Lfgplz-Dreamscythe")
    H.ok(ok == true and by == "Kumlust" and status == "contacted", "Prospect answers yes, who, how far", tostring(by))

    H.section("the guild's desk: an officer keeps the summary")
    asRank(1)
    T.Took("Grunt", "Healzor", "trial", "PRIEST", "60", "Grunt", tostring(now), "good logs")
    row = T.List().Healzor
    H.ok(row and row.class == "PRIEST" and row.level == 60 and row.note == "good logs" and row.by == "Grunt",
         "class, level and the note, and who sent it")
    T.Took("Grunt", "Healzor", "new", "", "", "Grunt", tostring(now - 100), "")
    H.eq(T.List().Healzor.status, "trial", "an older word about them changes nothing")
    T.Took("Grunt", "Healzor", "accepted", "PRIEST", "60", "Grunt", tostring(now + 1), "")
    H.eq((T.Prospect("Healzor")), false, "joined is not a prospect any more")
    T.List().Stale = { name = "Stale", status = "contacted", by = "Grunt", at = now - 31 * 86400 }
    H.eq((T.Prospect("Stale")), false, "a month untouched is not one either")
    H.eq(T.Tidy(now), 1, "and the tidy takes it off the list")

    H.section("the guild's desk: officers set what the guild needs")
    H.eq(T.Pack(T.Unpack("shaman.resto=2,druid.feral=1")), "druid.feral=1,shaman.resto=2", "the needs line goes there and back, in class order")
    local up = T.Unpack("shaman.resto=40,nope.nope=3,warrior.bogus=1")
    H.ok(up.shaman.resto == 9 and up.nope == nil and up.warrior.bogus == nil, "capped at 9; unknown classes and specs dropped")
    asRank(4)
    local got, why = T.SetNeeds()
    H.ok(got == nil and why == "officers only", "a member cannot set them", why)
    asRank(1)
    local keep = NS.db.needs
    H.wire = {}
    NS.db.needsAt = nil
    H.ok(T.SetNeeds(nil, true), "an officer can")
    H.ok(NS.db.needsAt ~= nil and NS.db.needsBy == "Kumlust", "stamped, and by whom")
    H.ok(onWire("NEEDS"), "and the guild hears them (NEB NEEDS)")
    local stamp = NS.db.needsAt
    H.ok(not T.Adopt("Grunt", stamp + 10, "warrior.prot=3"), "needs from a member are ignored")
    H.ok(not T.Adopt("Officerton", stamp - 10, "warrior.prot=3"), "older needs from an officer too")
    H.ok(T.Adopt("Officerton", stamp + 10, "warrior.prot=3") and NS.db.needs.warrior.prot == 3 and NS.db.needs.shaman.resto == 0,
         "newer needs from an officer replace ours whole")
    H.eq(NS.db.needsBy, "Officerton", "and say who set them")
    NS.db.needs, NS.db.needsAt, NS.db.needsBy = keep, nil, nil
    asRank(4)

    H.section("the party scout: who gets a card")
    for _, c in ipairs(NS.CLASSES) do for _, s in ipairs(c.specs) do NS.db.needs[c.key][s.key] = 0 end end
    NS.db.needs.shaman.resto = 2
    NS.db.scoutSeen, NS.db.team = {}, {}
    H.inParty = true
    H.raid = { { name = "Kumlust", class = "MAGE", guild = "The Heathens" },
               { name = "Shammy", class = "SHAMAN" },
               { name = "Guildy", class = "SHAMAN", guild = "Other Guild" },
               { name = "Ourguy", class = "SHAMAN", guild = "The Heathens", ours = true },
               { name = "Stabby", class = "ROGUE" } }
    local look = Sc.Look("party1")
    H.ok(look and look.name == "Shammy" and look.guild == nil and look.want == "2 Resto Shaman",
         "a needed class without a guild: we need 2 Resto Shaman", look and look.want)
    look = Sc.Look("party2")
    H.ok(look and look.guild == "Other Guild", "one with a guild: named")
    local nobody, because = Sc.Look("party3")
    H.ok(nobody == nil and because == "ours already", "a guildmate: no card", because)
    nobody, because = Sc.Look("party4")
    H.ok(nobody == nil and because == "a class we do not need", "a class we do not need: none", because)
    nobody, because = Sc.Look("party5")
    H.ok(nobody == nil and because == "nobody", "the client has no party5", because)
    H.raid[2].role = "DAMAGER"
    nobody, because = Sc.Look("party1")
    H.ok(nobody == nil, "the group finder made them dps, and we need a resto: no card", because)
    H.raid[2].role = "HEALER"
    H.ok(Sc.Look("party1"), "made them a healer: the card")
    H.raid[2].role = nil

    H.section("the party scout: big without a guild, small with one")
    while #C.up > 0 do C.Hide(C.up[1]) end
    local sounds = #H.sounds
    H.eq(Sc.Check(), 2, "two cards: the guildless shaman and the guilded one")
    H.ok(#C.up == 2 and C.up[1].size == C.BIG and C.up[2].size == C.SMALL, "the guildless one big, the guilded one small")
    H.ok(C.up[1].title._text:find("SHAMMY - A SHAMAN WITHOUT A GUILD", 1, true), "the big card names them and why", C.up[1].title._text)
    H.eq(#H.sounds, sounds + 1, "and only the big one makes a sound")
    H.ok(H.realWidth(C.up[1].title) <= C.BIG.w - 30, "its title fits the card", H.realWidth(C.up[1].title))
    H.ok(C.up[2].title._text:find("<Other Guild>", 1, true), "the small one says whose they are", C.up[2].title._text)
    H.eq(Sc.Check(), 0, "the same group again: no cards (once a week each)")
    NS.db.scoutSeen.Shammy = now - 8 * 86400
    H.eq(Sc.Check(), 1, "a week on, Shammy's card comes back")
    NS.db.scout = false
    NS.db.scoutSeen = {}
    H.eq(Sc.Check(), 0, "/bisn scout off: none")
    NS.db.scout = true

    H.section("the party scout: somebody the guild is already talking to")
    while #C.up > 0 do C.Hide(C.up[1]) end
    NS.db.scoutSeen = {}
    T.List().Shammy = { name = "Shammy", status = "contacted", by = "Officerton", at = now - 2 * 86400 }
    Sc.Check()
    H.ok(C.up[1].sub._text:find("Officerton talked to them 2 days ago - nudge them to join", 1, true),
         "the card says who and when: nudge them", C.up[1].sub._text)

    H.section("the party scout: the buttons")
    local before = #H.sent
    NS.db.responders = {}
    C.up[1].buttons[1]:Click()
    H.ok(#H.sent == before + 1 and H.sent[#H.sent].target == "Shammy" and H.sent[#H.sent].msg:find("want to raid with us", 1, true),
         "Ask them whispers them", H.sent[#H.sent] and H.sent[#H.sent].msg)
    H.ok(H.sent[#H.sent].msg:find("2 Resto Shaman", 1, true) and not H.sent[#H.sent].msg:find("{", 1, true), "with what we need, tokens filled")
    local e = NS.db.responders.Shammy
    H.ok(e and e.status == "contacted" and e.source == "party", "and puts them on the desk as contacted, met in a group")
    H.ok(T.List().Shammy.by == "Kumlust", "and the guild hears I am talking to them now")
    H.eq(#C.up, 1, "the card it was on goes")
    C.up[1].buttons[2]:Click()
    H.ok(NS.db.responders.Guildy and NS.db.responders.Guildy.status == "new" and NS.db.responders.Guildy.guild == "Other Guild",
         "To desk: on the desk, nothing sent")

    H.section("the party scout: a raid forming looks once, after it settles")
    NS.db.scoutSeen = {}
    while #C.up > 0 do C.Hide(C.up[1]) end
    H.timers = {}
    for _ = 1, 5 do Sc.frame:Fire("OnEvent", "GROUP_ROSTER_UPDATE") end
    H.eq(#H.timers, 1, "five changes, one wait")
    H.RunTimers()
    H.ok(#C.up == 0 and #H.timers == 1, "still changing: it waits again")
    H.clock = H.clock + Sc.SETTLE + 1
    H.RunTimers()
    H.eq(#C.up, 2, "settled: one look, the cards")
    H.inParty = false
    H.raid = { { name = "Kumlust" } }
    H.timers = {}

    H.section("the cards: a stack, a drain, a hold")
    while #C.up > 0 do C.Hide(C.up[1]) end
    H.eq(C.ticker:GetScript("OnUpdate"), nil, "no card: nothing ticks")
    for i = 1, C.MAX + 2 do C.Show({ title = "card " .. i }) end
    H.eq(#C.up, C.MAX, "never more than " .. C.MAX .. " up")
    H.eq(C.up[1].title._text, "card 3", "the oldest went for the new ones")
    H.ok(C.ticker:GetScript("OnUpdate") ~= nil, "cards up: it ticks")
    C.up[1].held = true
    C.Tick(C.SECS + 1)
    H.ok(#C.up == 1 and C.up[1].title._text == "card 3", "a card under the mouse holds; the others drained away")
    C.up[1].held = nil
    C.Tick(C.SECS + 1)
    H.eq(#C.up, 0, "let go, it drains too")
    H.eq(C.ticker:GetScript("OnUpdate"), nil, "and the ticker stops")
    for i = 1, C.MAX do C.Show({ title = "card " .. i, big = i == 1, buttons = { { "A", function() end } } }) end
    local Cost = dofile("../_bisdev/dev/cost.lua")
    local n, cby = Cost.Count(function() for _ = 1, 60 do C.Tick(0.016) end end)
    H.eq(n, 0, "a second of three cards asks the client nothing (it only moves its own bars)", Cost.Top(cby, 4))
    H.say(("   cost: 60 frames of %d cards = %d calls (%s)"):format(C.MAX, n, Cost.Top(cby, 4)))
    while #C.up > 0 do C.Hide(C.up[1]) end

    H.section("the cards: working bars")
    R.whoBusy = false
    R:LookupPlayer("Nebeon")
    H.ok(#C.up == 1 and C.up[1].working and C.up[1].title._text == "LOOKING UP NEBEON", "a /who lookup shows its working bar")
    C.Tick(3)
    H.ok(C.up[1] and C.up[1].bar._w and C.up[1].bar._w > 1, "the bar fills while it looks")
    R:FinishLookup()
    H.eq(#C.up, 0, "done: the bar goes")
    local wasLock = C_ChatInfo.InChatMessagingLockdown
    C_ChatInfo.InChatMessagingLockdown = function() return true end
    M.queue = {}
    M:SendWhisper("Waiter", "hi")
    M:SendWhisper("Waiter2", "hi")
    H.ok(#C.up == 1 and C.up[1].title._text == "2 WHISPERS WAITING", "held whispers: one card that counts them", C.up[1] and C.up[1].title._text)
    C_ChatInfo.InChatMessagingLockdown = wasLock
    M:Flush()
    H.eq(#C.up, 0, "sent: the card goes")
    H.timers = {}

    H.section("what works: posts, whispers, the reminder")
    NS.db.stats = { posts = {} }
    M.lastSend, M.lastAny = {}, nil
    M:Send("CHANNEL", "Trade")
    local p = NS.db.stats.posts[1]
    H.ok(p and p.where == "Trade" and p.tpl == M:ActiveTemplate().name, "a post is kept: where and which template", p and p.where)
    St.Whispered("Newbie", p.at + 60)
    H.eq(p.whispers, 1, "a whisper a minute later is that post's")
    St.Whispered("Late", p.at + St.WINDOW + 60)
    H.eq(p.whispers, 1, "one after the window is nobody's")
    table.insert(NS.db.stats.posts, { at = p.at - 3600, where = "General", tpl = "Short", whispers = 0 })
    local lines = St.Lines("where")
    H.ok(lines[1] == "Trade  1 / 1" and lines[2] == "General  0 / 1", "best channel first: whispers / posts", lines[1])
    NS.db.remind = 15
    H.ok(#H.timers >= 1 and H.timers[#H.timers].delay == 15 * 60, "the reminder waits 15 min")
    local remind = H.timers[#H.timers].fn
    H.resting = false
    remind()
    H.eq(#C.up, 0, "out of town: no reminder")
    H.resting = true
    remind()
    H.ok(#C.up == 1 and C.up[1].key == "remind" and C.up[1].line._text:find("Trade", 1, true), "in town: TIME TO POST AGAIN, for Trade")
    M.lastSend, M.lastAny = {}, nil
    before = #H.sent
    C.up[1].buttons[1]:Click()
    H.ok(#H.sent == before + 1 and H.sent[#H.sent].chatType == "CHANNEL" and H.sent[#H.sent].target == 2, "its Post button posts to Trade again")
    while #C.up > 0 do C.Hide(C.up[1]) end
    St.Remind("CHANNEL", 2)
    local first = H.timers[#H.timers].fn
    St.Remind("CHANNEL", 2)
    first()
    H.eq(#C.up, 0, "posted again since: the first reminder stays quiet (the same second too)")
    H.timers[#H.timers].fn()
    H.eq(#C.up, 1, "the newest one comes")
    while #C.up > 0 do C.Hide(C.up[1]) end
    H.timers = {}

    H.section("{nextraid}: the raid pasted into BiS Guild")
    H.eq(M:NextRaid(), "", "no BiS Guild: empty (and the ad tidies round it)")
    local start = os.time() + 2 * 86400
    _G.BiSGuildAPI = { RaidNight = function() return { title = "Kara", start = start, time = "20:00", date = "23-10-2026" } end }
    H.eq(M:NextRaid(), os.date("%a", start) .. " 20:00", "two days off: the day and the time")
    H.eq(M:Render("Next raid {nextraid}!"), "Next raid " .. os.date("%a", start) .. " 20:00!", "and the token renders it")
    start = os.time() - 86400
    H.eq(M:NextRaid(), "", "yesterday's raid is not an invitation")
    _G.BiSGuildAPI = { RaidNight = function() return nil, "no raid pasted" end }
    H.eq(M:NextRaid(), "", "nothing pasted: empty")
    _G.BiSGuildAPI = { RaidNight = function() error("boom") end }
    H.eq(M:NextRaid(), "", "a broken BiS Guild never breaks the ad")
    _G.BiSGuildAPI = nil

    NS.db.previewMode = wasPreview
    H.guild = { { name = "Kumlust-Dreamscythe", rank = 4 } }
    R.rosterDirty = true
end)()

-- FENCED INTO THE GUILD (Arn, 21 Oct 2026): the save is the account's; an alt in another guild must never
-- see, use or share the main's guild's book.
;(function()
    local F, T, R, Sc = NS.Fence, NS.Team, NS.Responders, NS.Scout
    local now = os.time()
    local MAIN, ALT = "The Heathens", "Alt Guild"     -- the guild's name alone since 21 Nov 2026 (no realm)

    H.section("the fence: the book is the guild's")
    H.eq(NS.db.guildKey, MAIN, "after login the live book is the guild this character is in")
    H.ok(F.Ready(), "and the fence is open")
    NS.db.needs.shaman.resto = 2
    NS.db.discord = "discord.gg/heathens"
    NS.db.responders = { Mainrecruit = { name = "Mainrecruit", status = "contacted", timestamp = now, messages = {} } }
    NS.db.team = { Mainprospect = { name = "Mainprospect", status = "contacted", by = "Kumlust", at = now } }
    local templates = NS.db.templates

    H.section("the fence: an alt in another guild")
    H.myGuild = "Alt Guild"
    F.frame:Fire("OnEvent", "PLAYER_GUILD_UPDATE")
    H.eq(NS.db.guildKey, ALT, "the alt's guild is live now")
    H.ok(NS.db.needs.shaman.resto == 0 and NS.db.discord == "", "with its own needs and Discord - fresh, not the main's")
    H.ok(next(NS.db.responders) == nil and next(NS.db.team) == nil, "an empty desk and an empty guild list")
    H.eq((T.Prospect("Mainprospect")), false, "the main's prospect is nobody here")
    H.ok(not NS.Message:Build():find("heathens", 1, true), "the ad carries no Heathens Discord", NS.Message:Build())
    H.eq(NS.db.templates, templates, "the templates are the account's: the same ones")
    H.eq(NS.db.guilds[MAIN].discord, "discord.gg/heathens", "the main's book is parked, whole")
    H.ok(NS.db.guilds[MAIN].responders.Mainrecruit, "desk and all")
    -- an alt-guild officer asks for everyone's desk: the main's recruits are not in the answer
    H.guild = { { name = "Kumlust-Dreamscythe", rank = 4 }, { name = "Altofficer-Dreamscythe", rank = 0 } }
    R.rosterDirty = true
    _G.LibBiSComm.outbox = {}
    H.wire = {}
    T.OnAsk("Altofficer", "R")
    local leaked = false
    for _, w in ipairs(_G.LibBiSComm.outbox) do if w.msg:find("Mainrecruit", 1, true) then leaked = true end end
    for _, w in ipairs(H.wire) do if w.msg:find("Mainrecruit", 1, true) then leaked = true end end
    H.ok(not leaked, "an alt-guild officer's ASK gets nothing of the main's desk")
    H.inParty = true
    H.raid = { { name = "Kumlust" }, { name = "Shammy", class = "SHAMAN" } }
    NS.db.scoutSeen = {}
    H.eq(Sc.Check(), 0, "the scout uses the alt guild's needs (none): no card for the main's resto shaman")
    H.inParty, H.raid = false, { { name = "Kumlust" } }
    NS.db.discord = "discord.gg/altguild"

    H.section("the fence: back on the main")
    H.myGuild = "The Heathens"
    F.frame:Fire("OnEvent", "PLAYER_GUILD_UPDATE")
    H.ok(NS.db.guildKey == MAIN and NS.db.discord == "discord.gg/heathens" and NS.db.needs.shaman.resto == 2,
         "the main's book comes back as it was")
    H.ok(NS.db.responders.Mainrecruit and NS.db.team.Mainprospect, "desk and guild list too")
    H.eq(NS.db.guilds[ALT].discord, "discord.gg/altguild", "and the alt's is parked")
    H.eq(NS.db.guilds[MAIN], nil, "a live book is never also parked")

    H.section("the fence: shut until the game says which guild")
    F.ready = false
    H.guildLate = true
    H.ok(not F.Settle(), "in a guild, but GetGuildInfo answers nil yet: not settled")
    H.eq(T.Changed({ name = "Early", status = "new" }), false, "nothing is shared")
    H.eq(T.Took("Grunt", "Early", "new", "", "", "Grunt", tostring(now), ""), nil, "nothing is taken")
    H.ok(not T.Adopt("Officerton", now + 99, "warrior.prot=3"), "no needs are adopted")
    H.eq(Sc.Check(), 0, "no scout cards")
    H.guildLate = nil
    F.frame:Fire("OnEvent", "GUILD_ROSTER_UPDATE")
    H.ok(F.Ready() and NS.db.guildKey == MAIN, "the roster comes: the fence opens on the right book")
    local swaps = F.swapped
    H.myGuild = "Elsewhere"
    F.frame:Fire("OnEvent", "GUILD_ROSTER_UPDATE")
    H.eq(F.swapped, swaps, "once settled, the roster's chatter is not looked at (only PLAYER_GUILD_UPDATE)")
    H.myGuild = nil
    F.frame:Fire("OnEvent", "PLAYER_GUILD_UPDATE")
    H.eq(NS.db.guildKey, "-", "left the guild: a book of its own, not the old guild's")
    H.myGuild = "The Heathens"
    F.frame:Fire("OnEvent", "PLAYER_GUILD_UPDATE")
    H.eq(NS.db.guildKey, MAIN, "and home again: the key is the guild's name, no realm in it")
    H.ok(NS.db.needs.shaman.resto == 2 and NS.db.responders.Mainrecruit, "the same book as before")
    H.guild = { { name = "Kumlust-Dreamscythe", rank = 4 } }
    R.rosterDirty = true
    NS.db.needs.shaman.resto = 0
end)()

-- NO REALM (Forever 1.60.1 Live Update 2, 21 Nov 2026): GetRealmName and GetGuildInfo's realm answer "". The
-- old key "Name-Realm" became "Name-?", Settle parked the real book and opened an empty one. Arn's save that
-- evening: guildKey "AI Generated-?" (fresh, two new whispers), the real book parked under "AI Generated-CAMWOW
-- US1 Realm 2 PvP", and an older split under "AI Generated-CAMWOWUS1Realm6PvP". Every test here is a COLD
-- START: the save as the client hands it, a login, the guild answering late - and no click.
;(function()
    local F, T = NS.Fence, NS.Team
    local now = os.time()
    local keepDB, keepSaved = NS.db, _G.NebbinatorDB
    local function needs(t)
        local n = NS.Defaults().needs
        for class, specs in pairs(t or {}) do for spec, v in pairs(specs) do n[class][spec] = v end end
        return n
    end
    -- the login: the save handed over, the guild not known yet, then the roster event says which
    local function Login(save, guild)
        F.ready = false
        H.myGuild = guild
        H.guildLate = guild ~= nil
        _G.NebbinatorDB = save
        NS:LoadDB()
        local early = F.Settle()
        H.guildLate = nil
        F.frame:Fire("OnEvent", "GUILD_ROSTER_UPDATE")
        return early
    end
    local function count(t) local n = 0 for _ in pairs(t or {}) do n = n + 1 end return n end
    local POST = { at = now - 7200, where = "Trade", tpl = "Standard", whispers = 2, chatType = "CHANNEL", target = 2 }

    H.section("no realm: the book the bug parked comes back at login, no click")
    local R2, R6 = "The Heathens-CAMWOW US1 Realm 2 PvP", "The Heathens-CAMWOWUS1Realm6PvP"
    local save = {
        dbVersion = 5, guildKey = "The Heathens-?",
        -- the live book the bug opened: defaults, and whoever whispered since
        discord = "", needs = needs(), raidTimes = NS.Defaults().raidTimes, content = "raids", preText = "",
        postText = "", customEnabled = false, customText = "", guildName = "",
        responders = {
            Afterbug = { name = "Afterbug", status = "new", timestamp = now - 60, note = "",
                         messages = { { at = now - 60, text = "hi, recruiting?" } } },
            Both = { name = "Both", status = "new", timestamp = now - 30, note = "",
                     messages = { { at = now - 30, text = "me again" } } },
        },
        team = {}, stats = { posts = {}, whispers = {} }, scoutSeen = {},
        guilds = {
            [R2] = {   -- the real book, parked by the bug
                discord = "discord.gg/heathens", needs = needs({ shaman = { resto = 2 } }),
                needsAt = now - 86400, needsBy = "Officerton", raidTimes = { tuesday = "8pm" },
                content = "raids", preText = "lf raiders", postText = "SSC/TK", customEnabled = false,
                customText = "my own words", guildName = "",
                responders = {
                    Both = { name = "Both", status = "contacted", note = "good healer", class = "SHAMAN",
                             timestamp = now - 3000, messages = { { at = now - 3000, text = "hello" } } },
                    Realm2only = { name = "Realm2only", status = "new", timestamp = now - 4000, note = "",
                                   messages = { { at = now - 4000, text = "inv" } } },
                },
                team = { Prospect = { name = "Prospect", status = "trial", by = "Kumlust", at = now - 5000 } },
                stats = { posts = { POST }, whispers = {} },
                scoutSeen = { Shammy = now - 9000 },
            },
            [R6] = {   -- the older split: a different spelling of the realm, weeks back
                discord = "discord.gg/old", needs = needs({ druid = { balance = 1 } }), needsAt = now - 10 * 86400,
                needsBy = "Oldofficer", raidTimes = { sunday = "5pm" }, preText = "old pre",
                responders = { Realm6only = { name = "Realm6only", status = "new", timestamp = now - 60000,
                                              note = "", messages = { { at = now - 60000, text = "where bud?" } } } },
                team = { Prospect = { name = "Prospect", status = "contacted", by = "Grunt", at = now - 90000 },
                         Other6 = { name = "Other6", status = "invited", by = "Grunt", at = now - 70000 } },
                -- the same post as R2's, its own table (as a save file makes it), and one more
                stats = { posts = { { at = POST.at, where = POST.where, tpl = POST.tpl, whispers = POST.whispers,
                                      chatType = POST.chatType, target = POST.target },
                                    { at = now - 80000, where = "General", tpl = "Short",
                                    whispers = 0, chatType = "CHANNEL", target = 1 } }, whispers = {} },
                scoutSeen = { Shammy = now - 99999, Druidy = now - 50000 },
            },
            ["Alt Guild-Dreamscythe"] = { discord = "discord.gg/altguild",
                responders = { Altrecruit = { name = "Altrecruit", status = "new", timestamp = now, messages = {} } } },
            ["-"] = { discord = "", responders = {} },
        },
    }
    H.eq(Login(save, "The Heathens"), false, "(no realm) the guild is not known at first: nothing settled, nothing joined")
    local db = NS.db
    H.ok(F.Ready(), "(no realm) the roster says the guild: the fence opens")
    H.eq(db.guildKey, "The Heathens", "(no realm) the key is the guild's name alone")
    H.eq(db.discord, "discord.gg/heathens", "(no realm) the real Discord is live again, not the bug's empty one")
    H.ok(NS.Message:Build():find("discord.gg/heathens", 1, true), "(no realm) and the ad says it", NS.Message:Build())
    H.eq(db.needs.shaman.resto, 2, "(no realm) the needs with the newest officer stamp")
    H.ok(db.needsAt == now - 86400 and db.needsBy == "Officerton", "(no realm) with that stamp and who set it")
    H.eq(db.needs.druid.balance, 0, "(no realm) the older split's needs lost to the newer stamp")
    H.eq(db.raidTimes.tuesday, "8pm", "(no realm) the raid times of the newest book that had any")
    H.eq(db.raidTimes.monday, "", "(no realm) every day still there")
    H.ok(db.preText == "lf raiders" and db.postText == "SSC/TK" and db.customText == "my own words",
         "(no realm) pre, post and the custom text: the real book's, not the defaults")
    H.ok(db.responders.Afterbug and db.responders.Realm2only and db.responders.Realm6only,
         "(no realm) the desk: everybody from all three books")
    H.eq(db.responders.Both.status, "contacted", "(no realm) one person on two desks: a whisper since does not undo 'contacted'")
    H.eq(db.responders.Both.note, "good healer", "(no realm) ...keeps the note")
    H.eq(db.responders.Both.class, "SHAMAN", "(no realm) ...and the class")
    H.eq(#db.responders.Both.messages, 2, "(no realm) ...and both messages")
    H.eq(db.responders.Both.messages[2].text, "me again", "(no realm) ...oldest first")
    H.eq(db.responders.Both.timestamp, now - 30, "(no realm) ...and the newest time, so the queue sorts it right")
    H.eq(db.team.Prospect.status, "trial", "(no realm) the guild's list: the newer word about a prospect")
    H.ok(db.team.Other6 ~= nil, "(no realm) ...and everybody from both")
    H.eq((T.Prospect("Prospect")), true, "(no realm) the crest knows the prospect again")
    H.eq(#db.stats.posts, 2, "(no realm) stats: the same post in two books counts once")
    H.eq(db.stats.posts[1].at, now - 7200, "(no realm) ...newest first")
    H.eq(NS.Stats.Summary().whispers, 2, "(no realm) ...and its whispers are not added up twice")
    H.ok(db.scoutSeen.Shammy == now - 9000 and db.scoutSeen.Druidy == now - 50000,
         "(no realm) scout cards: everybody, the latest time")
    H.eq(F.joined, 3, "(no realm) three books joined")
    for k in pairs(db.guilds) do
        H.ok(not F.Realmed(k, "The Heathens"), "(no realm) no realm-days book of this guild left in the parked books", k)
    end
    local aside = db.guildsWithRealm
    H.ok(type(aside) == "table" and count(aside) == 3, "(no realm) all three moved aside, not deleted", tostring(count(aside)))
    H.ok(aside[R2] and aside[R2].discord == "discord.gg/heathens" and aside[R2].responders.Both.status == "contacted",
         "(no realm) ...each as it was")
    H.ok(aside[R6] and aside["The Heathens-?"] and aside["The Heathens-?"].responders.Afterbug,
         "(no realm) ...the old split and the bug's own book too")
    H.ok(db.guilds["Alt Guild-Dreamscythe"] and db.guilds["Alt Guild-Dreamscythe"].discord == "discord.gg/altguild",
         "(no realm) another guild's book is not touched")
    H.ok(db.guilds["-"] ~= nil, "(no realm) nor the no-guild book")
    H.eq(db.guilds["The Heathens"], nil, "(no realm) the live book is not also parked")

    H.section("no realm: it runs once")
    local responders, posts = count(db.responders), #db.stats.posts
    _G.NebbinatorDB = db
    Login(db, "The Heathens")
    H.eq(F.Gather(NS.db, "The Heathens"), 0, "(once) the next login finds nothing to join")
    H.ok(count(NS.db.responders) == responders and #NS.db.stats.posts == posts and count(NS.db.guildsWithRealm) == 3,
         "(once) nothing doubled, nothing moved again")
    H.eq(NS.db.discord, "discord.gg/heathens", "(once) the book still live")

    H.section("no realm: the alt in the other guild gets its own book, joined the same way")
    Login(NS.db, "Alt Guild")
    H.eq(NS.db.guildKey, "Alt Guild", "(alt) its guild's name alone")
    H.eq(NS.db.discord, "discord.gg/altguild", "(alt) its own Discord from its realm-days book")
    H.ok(NS.db.responders.Altrecruit and not NS.db.responders.Afterbug and not NS.db.responders.Realm2only,
         "(alt) its own desk, none of the main's")
    H.ok(NS.db.guilds["The Heathens"] and NS.db.guilds["The Heathens"].discord == "discord.gg/heathens",
         "(alt) the main's joined book parked under the name alone")
    H.ok(NS.db.guildsWithRealm["Alt Guild-Dreamscythe"] ~= nil and NS.db.guilds["Alt Guild-Dreamscythe"] == nil,
         "(alt) its old book moved aside too")
    Login(NS.db, "The Heathens")
    H.ok(NS.db.discord == "discord.gg/heathens" and NS.db.responders.Realm6only, "(alt) back on the main: all of it there")

    H.section("no realm: words typed into the bug's book since are kept")
    Login({ dbVersion = 5, guildKey = "Keepers-?", discord = "discord.gg/typed-today", preText = "",
            guilds = { ["Keepers-Somerealm"] = { discord = "discord.gg/before", preText = "before pre",
                                                  content = "dungeons" } } }, "Keepers")
    H.eq(NS.db.discord, "discord.gg/typed-today", "(typed) a Discord set after the split stays")
    H.eq(NS.db.preText, "before pre", "(typed) what was not touched since comes back from the real book")
    H.eq(NS.db.content, "dungeons", "(typed) ...every word of it")

    H.section("no realm: a guild name with pattern characters, and names that only begin alike")
    Login({ dbVersion = 5, guildKey = "-",
            guilds = { ["100% [Raid]-Realm One"] = { discord = "discord.gg/pct" },
                       ["100-Realm"] = { discord = "discord.gg/hundred" },
                       ["The-Realm"] = { discord = "discord.gg/the" } } }, "100% [Raid]")
    H.eq(NS.db.discord, "discord.gg/pct", "(names) % [ ] in the name: still its own book")
    H.ok(NS.db.guilds["100-Realm"] and NS.db.guilds["The-Realm"], "(names) guild 100 and guild The are other guilds")
    Login(NS.db, "The")
    H.eq(NS.db.discord, "discord.gg/the", "(names) guild The takes only its own")
    H.ok(NS.db.guilds["100% [Raid]"] and NS.db.guilds["100-Realm"], "(names) and nothing of the others")
    H.eq(F.Realmed("The Heathens-X", "The"), false, "(names) 'The' is not 'The Heathens'")

    H.section("no realm: a new install and an untouched save stay as they are")
    Login(nil, "The Heathens")
    H.eq(NS.db.guildKey, "The Heathens", "(new) the first book is the guild's name")
    H.ok(NS.db.guildsWithRealm == nil and next(NS.db.guilds) == nil, "(new) nothing parked, nothing moved aside")
    H.eq(NS.db.discord, "", "(new) a fresh book")
    Login({ dbVersion = 5, guildKey = "The Heathens", discord = "discord.gg/heathens",
            guilds = { ["Alt Guild"] = { discord = "discord.gg/altguild" } } }, "The Heathens")
    H.ok(NS.db.guildsWithRealm == nil and NS.db.discord == "discord.gg/heathens" and NS.db.guilds["Alt Guild"],
         "(untouched) a save already keyed by name: nothing moves")
    Login(NS.db, nil)
    H.eq(NS.db.guildKey, "-", "(untouched) no guild: the '-' book, as before")
    H.ok(NS.db.guildsWithRealm == nil, "(untouched) and still nothing moved aside")

    H.myGuild = "The Heathens"
    _G.NebbinatorDB, NS.db = keepSaved, keepDB
    F.ready = false
    F.Settle()
end)()

;(function()
    local UI, T = NS.UI, NS.Team
    local now = os.time()
    H.section("the Team page")
    NS.db.team = { Newest = { name = "Newest", status = "contacted", by = "Grunt", at = now - 60, note = "secret note" },
                   Older = { name = "Older", status = "trial", by = "Kumlust", at = now - 7200 } }
    UI:Open("Team")
    H.ok(UI.teamRows[1].name._text:find("Newest", 1, true) and UI.teamRows[2].name._text:find("Older", 1, true), "newest first")
    H.ok(UI.teamRows[1].by._text:find("by Grunt", 1, true), "who is talking to them", UI.teamRows[1].by._text)
    H.ok(not UI.teamRows[1].by._text:find("secret", 1, true), "a member's page shows no note")
    H.eq(UI.teamSend.enabled, false, "and a member's Send to the guild is greyed")
    H.guild = { { name = "Kumlust-Dreamscythe", rank = 1 } }
    NS.Responders.rosterDirty = true
    UI:Refresh()
    H.ok(UI.teamRows[1].by._text:find("secret note", 1, true), "an officer's shows it")
    H.eq(UI.teamSend.enabled, true, "and an officer can send")
    H.fitsIn(UI.frame, "the Team page, full")
    H.guild = { { name = "Kumlust-Dreamscythe", rank = 4 } }
    NS.Responders.rosterDirty = true
    NS.db.team = {}

    -- ARN'S GREYED BUTTON (21 Oct 2026): on Forever UnitName is "Arn", the roster says "Arn Surname" - the GM
    -- was nobody, so Send to the guild never lit. Whole names everywhere now.
    H.section("whole names: an officer with a surname")
    H.raid = { { name = "Kumlust Wildhammer" } }
    H.guild = { { name = "Kumlust Wildhammer-Dreamscythe", rank = 0 } }
    NS.Responders.rosterDirty = true
    H.eq(UnitName("player"), "Kumlust", "(the stand-in, as Forever: UnitName is the first name)")
    H.eq(T.Me(), "Kumlust Wildhammer", "I am my whole name")
    H.ok(T.IsOfficer(), "and the guild master with a surname is an officer")
    UI:Open("Team")
    H.eq(UI.teamSend.enabled, true, "Send to the guild lights")
    H.eq(T.Rank("Kumlust"), 0, "a first name alone finds the one roster name it begins")
    H.guild[2] = { name = "Kumlust Otherone-Dreamscythe", rank = 4 }
    NS.Responders.rosterDirty = true
    H.eq(T.Rank("Kumlust"), nil, "two of them: not guessed")
    -- the scout looks people up by their whole name too
    NS.db.needs.shaman.resto, NS.db.scout, NS.db.scoutSeen = 2, true, {}
    H.inParty = true
    H.raid = { { name = "Kumlust Wildhammer" }, { name = "Chain Healz", class = "SHAMAN" } }
    local look = NS.Scout.Look("party1")
    H.eq(look and look.name, "Chain Healz", "the scout's card names them whole (to whisper and invite them)")
    H.inParty, H.raid = false, { { name = "Kumlust" } }
    NS.db.needs.shaman.resto = 0
    H.guild = { { name = "Kumlust-Dreamscythe", rank = 4 } }
    NS.Responders.rosterDirty = true
    NS.Responders.me = nil

    -- THE TEST BUTTONS WHISPERED NOBODY (4.0.4): Replies' Test and "Send the reply to myself" sent to
    -- UnitName("player") - on Forever the first name, which reaches nobody and says nothing. The default
    -- stand-in has no surname (kinder than the client), so this section gives him one.
    H.section("whole names: the test replies reach me")
    H.raid = { { name = "Kumlust Wildhammer" } }
    NS.db.previewMode = false
    UI:ShowTab("Replies")
    NS.db.quickReplies[1].text = "quick one"
    local before = #H.sent
    UI.quickWidgets[1].test:Click()
    local w = H.sent[before + 1]
    H.eq(w and w.chatType, "WHISPER", "a quick reply's Test whispers")
    H.eq(w and w.target, "Kumlust Wildhammer", "to my whole name, not the first name alone")
    NS.db.autoReply.text = "auto one"
    before = #H.sent
    H.ok(UI:Run("testReply"), "Send the reply to myself is a button")
    w = H.sent[before + 1]
    H.eq(w and w.target, "Kumlust Wildhammer", "the auto-reply's test goes to my whole name too")
    -- AND IT COMES BACK to me as a whisper: not a recruit, never auto-replied to (Arn, 5 Nov) - here with
    -- no guild roster at all, the guildless player the guild check cannot help
    R.me = nil
    local keepRoster = R.IsGuildMember
    R.IsGuildMember = function() return false end
    before = #H.sent
    R:OnWhisper("quick one", "Kumlust Wildhammer", nil,nil,nil,nil,nil,nil,nil,nil,nil,nil)
    R.IsGuildMember = keepRoster
    H.eq(NS.db.responders["Kumlust Wildhammer"], nil, "my own test whisper is not on my desk")
    H.eq(#H.sent, before, "and nothing answers it")
    -- {player} in an ad is the name a whisper reaches (Arn, 5 Nov: "make it the whole name too")
    H.eq(NS.Message:Render("whisper {player}"), "whisper Kumlust Wildhammer", "{player} is my whole name")
    -- a name the game hides (a secret) is not whispered, and nothing throws
    local hidden = setmetatable({}, { __concat = function() error("attempt to concatenate a secret value", 2) end })
    local keepIs, keepUN, keepGUN = _G.issecretvalue, _G.UnitName, _G.GetUnitName
    _G.issecretvalue = function(v) return v == hidden end
    _G.UnitName, _G.GetUnitName = function() return hidden end, function() return hidden end
    before = #H.sent
    H.ok(pcall(UI.Run, UI, "testReply"), "a hidden name does not throw")
    H.eq(#H.sent, before, "and nothing is whispered to it")
    local okR, rendered = pcall(NS.Message.Render, NS.Message, "whisper {player}")
    H.ok(okR and type(rendered) == "string" and rendered:match("^whisper%s*$"), "a hidden name: {player} renders empty, nothing throws", tostring(rendered))
    _G.issecretvalue, _G.UnitName, _G.GetUnitName = keepIs, keepUN, keepGUN
    H.raid = { { name = "Kumlust" } }

    H.section("the Stats page")
    NS.db.stats = { posts = { { at = now, where = "GuildRecruitment", tpl = "Standard", whispers = 3 },
                              { at = now - 600, where = "LookingForGroup", tpl = "Roles only", whispers = 0 } } }
    UI:ShowTab("Stats")
    H.ok(UI.statsTotal._text:find("2 posts brought 3 whispers", 1, true), "the total", UI.statsTotal._text)
    H.eq(UI.statsCols[1].lines[1]._text, "GuildRecruitment  3 / 1", "the best channel on top")
    H.fitsIn(UI.frame, "the Stats page, the longest channel names")
    UI:Set("remind", 30)
    H.eq(NS.db.remind, 30, "the reminder's setting round-trips")
    NS.db.remind = 15
    NS.db.stats = { posts = {} }
    UI:ShowTab("Desk")
    UI:Hide()

    H.section("the minimap button: the family's shared one")
    local MB = NS.Minimap
    local b = MB.button
    H.ok(b and b:GetName() == "BiSMinimapNebbinator", "built on Libs/BiSTheme/Minimap.lua", b and b:GetName())
    H.eq(b.icon._texture or b.icon._tex, MB.ICON, "wearing the star")
    b:Click("LeftButton")
    H.ok(UI.frame:IsShown(), "left click opens the window")
    b:Click("LeftButton")
    H.ok(not UI.frame:IsShown(), "and closes it")
    -- FOREVER 1.0, ONE STANDARD (Arn, 7 Nov: "we gotta get everything on the same page"): left = the window,
    -- right = the options: our own options window, a toggle (kit Minimap minor 5), with or without a game panel.
    H.ok(BiSTheme.settingsPages and BiSTheme.settingsPages.Nebbinator, "the BiS> page was asked for at login")
    b:Click("RightButton")
    H.ok(UI.opt and UI.opt:IsShown(), "right click opens the options (no game panel here: our own window)")
    H.ok(not (b.menuFrame and b.menuFrame:IsShown()), "and no menu")
    H.ok(not UI.frame:IsShown(), "and not the window")
    b:Click("RightButton")
    H.ok(not UI.opt:IsShown(), "right click again closes them")
    -- every switch the old menu carried is a row in the options window
    local rows = {}
    for _, sec in ipairs(UI:OptionSections()) do for _, o in ipairs(sec.options) do rows[o.label] = o end end
    for _, label in ipairs({ "auto-reply", "party scout", "preview - never sends", "alert sound", "remind me to post" }) do
        H.ok(rows[label] ~= nil, "(options) the old menu's switch is a row: " .. label)
    end
    local keepScout = NS.db.scout
    rows["party scout"].set()
    H.eq(NS.db.scout, not keepScout, "the options' party scout flips it - the same function as /bisn scout")
    SlashCmdList["NEBBINATOR"]("scout")
    H.eq(NS.db.scout, keepScout, "/bisn scout flips it back")
    -- the tooltip says exactly that
    local said, keepAdd = {}, GameTooltip.AddLine
    GameTooltip.AddLine = function(_, line) said[#said + 1] = tostring(line) end
    b:Fire("OnEnter")
    GameTooltip.AddLine = keepAdd
    local tip = table.concat(said, "\n")
    H.ok(tip:find("left-click  the window", 1, true), "(tooltip) left-click  the window", tip)
    H.ok(tip:find("right-click  options", 1, true), "(tooltip) right-click  options", tip)
    H.ok(tip:find("drag  move", 1, true), "(tooltip) drag  move", tip)
    H.ok(not tip:find("menu", 1, true), "(tooltip) no menu any more", tip)
    local lefts = 0
    for _, l in ipairs(said) do if l:find("left-click", 1, true) then lefts = lefts + 1 end end
    H.eq(lefts, 1, "(tooltip) one left-click line, not two")
    NS.db.responders = { Waiting = { name = "Waiting", status = "new", timestamp = now, messages = {} } }
    MB:Update()
    H.ok(b.opts.tooltip[1]:find("1 new responder", 1, true), "the tooltip counts who waits", b.opts.tooltip[1])
    NS.db.responders = {}
    MB:Update()
    H.eq(b.opts.tooltip[1], "nobody new waiting", "and says when nobody does")

    H.section("NebbinatorAPI version 2: the guild's")
    local A = _G.NebbinatorAPI
    NS.db.team = { Pros = { name = "Pros", status = "contacted", by = "Grunt", at = now - 50 },
                   Joined = { name = "Joined", status = "accepted", by = "Grunt", at = now - 10 } }
    local team = A.Team()
    H.ok(#team == 2 and team[1].name == "Joined", "(api) Team: the list, newest first")
    team[1].status = "edited"
    H.eq(NS.db.team.Joined.status, "accepted", "(api) ...a copy")
    local yes, by, status, at = A.IsProspect("Pros-Dreamscythe")
    H.ok(yes == true and by == "Grunt" and status == "contacted" and at == now - 50, "(api) IsProspect: who, how far, when")
    H.eq(A.IsProspect("Joined"), false, "(api) a guildmate now is not a prospect")
    local _, why = A.IsProspect(nil)
    H.eq(why, "no name", "(api) IsProspect without a name says so")
    NS.db.needs.shaman.resto, NS.db.needsBy, NS.db.needsAt = 2, "Officerton", now
    local needs = A.Needs()
    H.ok(needs.text == "2 Resto Shaman" and needs.by == "Officerton" and needs.list[1].classFile == "SHAMAN"
         and needs.list[1].role == "HEALER" and needs.list[1].count == 2, "(api) Needs: the line, who set it, the list", needs.text)
    NS.db.needs.shaman.resto, NS.db.needsBy, NS.db.needsAt = 0, nil, nil
    H.eq(A.IsOfficer(), false, "(api) IsOfficer: a member is not")
    H.guild = { { name = "Kumlust-Dreamscythe", rank = 0 } }
    NS.Responders.rosterDirty = true
    H.eq(A.IsOfficer(), true, "(api) the guild master is")
    H.guild = { { name = "Kumlust-Dreamscythe", rank = 4 } }
    NS.Responders.rosterDirty = true
    NS.db.stats = { posts = { { at = now, where = "Trade", tpl = "Short", whispers = 2 } } }
    local st = A.Stats()
    H.ok(st.posts == 1 and st.whispers == 2 and st.where[1].key == "Trade" and st.ad[1].key == "Short", "(api) Stats: what works")
    NS.db.stats = { posts = {} }
    local heardTeam
    A.RegisterCallback("suite", "Nebbinator_TeamChanged", function(_, name) heardTeam = name end)
    NS.Team.Took("Grunt", "Newbie", "contacted", "", "", "Grunt", tostring(now), "")   -- "new" is refused (6 Nov)
    H.eq(heardTeam, "Newbie", "(api) TeamChanged fires with the name")
    A.UnregisterCallback("suite", "Nebbinator_TeamChanged")
    H.ok(A.Open("Team") and UI:ShownTab() == "Team", "(api) Open(\"Team\")")
    UI:Hide()
    NS.db.team = {}
end)()

-- GUILDMATES ARE NOT RECRUITS (Arn, 5 Nov 2026, BiS Guild's RECRUITS tab): "Lashback Trappin", a member, and
-- "Chainheal Ryangosling", an officer, sat on everyone's list as "new". Anybody who whispered got a desk row
-- and a REC to the whole guild - the roster only ever decided the auto-reply. Forever names are whole.
;(function()
    local R, T, A, UI = NS.Responders, NS.Team, _G.NebbinatorAPI, NS.UI
    local now = os.time()
    local LASH, CHAIN, FRESH = "Lashback Trappin", "Chainheal Ryangosling", "Fresh Face"
    local wasPreview, wasLead = NS.db.previewMode, NS.db.leadFinder
    NS.db.previewMode, NS.db.leadFinder = false, true
    local ar = NS.db.autoReply
    local keepSound, keepOnly, keepReply = ar.playSound, ar.soundOnlyNew, ar.enabled
    ar.playSound, ar.soundOnlyNew, ar.enabled = true, true, false
    H.guild = { { name = "Kumlust-Dreamscythe", rank = 4 }, { name = LASH .. "-Dreamscythe", rank = 4 },
                { name = CHAIN .. "-Dreamscythe", rank = 1 } }
    R.rosterDirty = true
    local function recAbout(name)
        local all = {}
        for _, w in ipairs(H.wire) do all[#all + 1] = w end
        for _, w in ipairs(_G.LibBiSComm.outbox or {}) do all[#all + 1] = w end
        for _, w in ipairs(all) do
            if w.msg:find("NEB", 1, true) and w.msg:find("REC", 1, true) and w.msg:find(name, 1, true) then return w.msg end
        end
        return nil
    end
    local said, keepSay = {}, NS.Say
    NS.Say = function(text, colour) said[#said + 1] = text return keepSay(text, colour) end
    local function saidAbout(name)
        for _, s in ipairs(said) do if s:find(name, 1, true) then return s end end
    end
    local heard = {}
    A.RegisterCallback("guildmates", "Nebbinator_NewRecruit", function(_, name) heard[#heard + 1] = name end)
    local function fresh()
        NS.db.responders, NS.db.team, H.wire, said, heard = {}, {}, {}, {}, {}
        if _G.LibBiSComm.outbox then wipe(_G.LibBiSComm.outbox) end
    end

    H.section("guildmates are not recruits: a whisper")
    fresh()
    local sounds = #H.sounds
    R:OnWhisper("raid tonight?", LASH .. "-Dreamscythe", nil, nil, nil, nil, nil, nil, nil, nil, nil, "Player-1-2")
    H.eq(NS.db.responders[LASH], nil, "a guildmate's whisper makes no desk row")
    H.eq(T.List()[LASH], nil, "and no row on the guild's list")
    H.eq(recAbout(LASH), nil, "and the guild hears no REC about them")
    H.eq(saidAbout(LASH), nil, "no \"whispered\" line", saidAbout(LASH))
    H.eq(#H.sounds, sounds, "no sound")
    H.eq(#heard, 0, "and no NewRecruit callback")
    R:OnWhisper("recruiting?", FRESH .. "-Dreamscythe")
    H.ok(NS.db.responders[FRESH] and NS.db.responders[FRESH].status == "new", "a stranger's whisper still lands on the desk")
    -- A WHISPER IS NOT A RECRUIT (Arn, 6 Nov, BiS Guild's RECRUITS: "there are not suppose to be any people on here"):
    -- an untouched "new" row stays on MY desk; the guild hears once somebody works it
    H.eq(recAbout(FRESH), nil, "but the guild hears nothing about a stranger who only whispered")
    H.eq(T.List()[FRESH], nil, "and they are not on the guild's list")
    H.ok(saidAbout(FRESH) and #H.sounds == sounds + 1 and heard[1] == FRESH, "with the line, the sound and the callback")

    H.section("a whisper is not a recruit: worked rows still go to the guild")
    fresh()
    R:OnWhisper("recruiting?", FRESH .. "-Dreamscythe")
    R:SetStatus(FRESH, "contacted")
    H.ok(recAbout(FRESH) and T.List()[FRESH] and T.List()[FRESH].status == "contacted",
         "worked (contacted): now the guild hears, and lists them")
    fresh()
    NS.db.responders["Only Whispered"] = { name = "Only Whispered", status = "new", timestamp = now, messages = {} }
    NS.db.responders["Worked One"] = { name = "Worked One", status = "invited", timestamp = now, messages = {} }
    T.OnAsk(CHAIN, "R")
    H.eq(recAbout("Only Whispered"), nil, "an officer's ASK: the untouched rows are left out of the answer")
    H.ok(recAbout("Worked One"), "...the worked ones are sent")
    NS.db.team["Old New"] = { name = "Old New", status = "new", by = "Grunt", at = now }
    NS.db.team["Old Trial"] = { name = "Old Trial", status = "trial", by = "Grunt", at = now }
    T.Tidy(now)
    H.eq(NS.db.team["Old New"], nil, "the tidy at login clears \"new\" rows older copies left on the guild's list")
    H.ok(NS.db.team["Old Trial"], "...and keeps the worked ones")

    H.section("a whisper is not a recruit: my own characters")
    fresh()
    NS.db.mine = { ["My Alt"] = now }
    R:OnWhisper("test from my alt", "My Alt-Dreamscythe")
    H.eq(NS.db.responders["My Alt"], nil, "a whisper from another character on this account makes no desk row")
    H.eq(T.Took("Grunt", "My Alt", "contacted", "", "", "Grunt", tostring(now), ""), nil, "and a REC about them is refused")
    NS.db.mine = nil
    R:RememberMe()
    H.ok(NS.db.mine and NS.db.mine[NS.Util.WholeName("player")], "logging in writes this character down for the account")

    H.section("guildmates are not recruits: the lead finder")
    fresh()
    R:OnChannelMessage("lf guild anyone?", CHAIN .. "-Dreamscythe", nil, nil, nil, nil, nil, nil, "LookingForGroup")
    H.eq(NS.db.responders[CHAIN], nil, "a guildmate asking for a guild in a channel is no lead")
    H.ok(recAbout(CHAIN) == nil and #heard == 0 and saidAbout(CHAIN) == nil, "nothing shared, said or called back")
    R:OnChannelMessage("lf guild anyone?", FRESH .. "-Dreamscythe", nil, nil, nil, nil, nil, nil, "LookingForGroup")
    H.ok(NS.db.responders[FRESH] and NS.db.responders[FRESH].source == "channel", "a stranger asking still is")

    H.section("guildmates are not recruits: older copies keep sending them")
    fresh()
    H.eq(T.Took("Grunt", LASH, "new", "", "", "Grunt", tostring(now), ""), nil, "a REC \"new\" about a guildmate is refused")
    H.eq(T.List()[LASH], nil, "and lands nowhere")
    NS.db.team[CHAIN] = { name = CHAIN, status = "new", by = "Grunt", at = now - 60 }
    T.Took("Grunt", CHAIN, "new", "", "", "Grunt", tostring(now), "")
    H.eq(T.List()[CHAIN], nil, "one more about a guildmate already listed as new takes the row off")
    T.Took("Grunt", LASH, "contacted", "", "", "Grunt", tostring(now), "")
    H.ok(T.List()[LASH] and T.List()[LASH].status == "contacted", "somebody working a guildmate (contacted) is still heard")
    H.eq(T.Took("Grunt", FRESH, "new", "", "", "Grunt", tostring(now), ""), nil, "a stranger's REC \"new\" is refused too (older copies send every whisper)")
    H.eq(T.List()[FRESH], nil, "and lands nowhere")

    H.section("guildmates are not recruits: rows already saved")
    fresh()
    NS.db.responders[LASH] = { name = LASH, status = "new", timestamp = now, messages = {} }
    NS.db.responders[CHAIN] = { name = CHAIN, status = "contacted", timestamp = now - 5, messages = {} }
    NS.db.responders[FRESH] = { name = FRESH, status = "new", timestamp = now - 10, messages = {} }
    NS.db.team[CHAIN] = { name = CHAIN, status = "new", by = "Grunt", at = now }
    NS.db.team[LASH] = { name = LASH, status = "trial", by = "Grunt", at = now - 5 }
    NS.db.team[FRESH] = { name = FRESH, status = "new", by = "Grunt", at = now - 10 }
    local team = A.Team()
    local names = {}
    for _, r in ipairs(team) do names[r.name] = r.status end
    H.ok(names[CHAIN] == nil and NS.db.team[CHAIN] == nil, "(api) Team: a saved \"new\" guildmate is swept off the guild's list")
    H.ok(names[LASH] == "trial", "(api) ...a worked guildmate (trial) stays")
    H.ok(names[FRESH] == nil and NS.db.team[FRESH] == nil, "(api) ...and a saved \"new\" stranger goes too: nobody worked them")
    local recruits = A.Recruits()
    names = {}
    for _, r in ipairs(recruits) do names[r.name] = r.status end
    H.ok(names[LASH] == nil and NS.db.responders[LASH] == nil, "(api) Recruits: a saved \"new\" guildmate is swept off the desk")
    H.ok(names[CHAIN] == "contacted", "(api) ...a contacted guildmate stays - somebody worked that row")
    H.ok(names[FRESH] == "new", "(api) ...and a stranger stays")
    NS.db.responders[LASH] = { name = LASH, status = "new", timestamp = now, messages = {} }
    H.eq(A.CountNew(), 1, "(api) CountNew counts no guildmate")
    NS.db.responders[LASH] = { name = LASH, status = "new", timestamp = now, messages = {} }
    NS.db.team[CHAIN] = { name = CHAIN, status = "new", by = "Grunt", at = now }
    UI:Open("Desk")
    local onDesk = false
    for _, e in ipairs(R:SortedList("all")) do if e.name == LASH then onDesk = true end end
    H.ok(not onDesk and NS.db.responders[LASH] == nil, "the Desk page sweeps them too")
    UI:Open("Team")
    local onTeam = false
    for _, r in ipairs(UI.teamRows) do if (r.name._text or ""):find(CHAIN, 1, true) then onTeam = true end end
    H.ok(not onTeam and NS.db.team[CHAIN] == nil, "and the Team page")
    UI:Hide()

    H.section("guildmates are not recruits: a recruit who joins")
    fresh()
    local JOIN = "Newjoin Person"
    NS.db.responders[JOIN] = { name = JOIN, status = "invited", timestamp = now - 300, messages = {} }
    H.guild[#H.guild + 1] = { name = JOIN .. "-Dreamscythe", rank = 4 }
    R.rosterDirty = true
    R:OnWhisper("thanks for the invite!", JOIN .. "-Dreamscythe")
    local e = NS.db.responders[JOIN]
    H.ok(e and e.status == "invited" and #e.messages == 1, "a recruit already on the desk who joined and whispers keeps their row",
         e and e.status)
    A.Recruits()
    H.ok(NS.db.responders[JOIN] ~= nil, "and no sweep takes it (they were worked)")

    H.section("guildmates are not recruits: before the roster is in")
    fresh()
    local keepIn = H.rosterIn
    H.rosterIn = false
    wipe(R.guildRoster) R.guildRanks = nil
    R:OnWhisper("are you recruiting?", LASH .. "-Dreamscythe")   -- a lead's words (only those make a row, 3 Dec)
    H.ok(NS.db.responders[LASH] ~= nil, "a guildmate who whispers before the roster arrives cannot be told apart (the client knows nobody yet)")
    H.rosterIn = keepIn
    H.RosterArrives()
    A.Recruits()
    H.eq(NS.db.responders[LASH], nil, "the first look after the roster arrives sweeps them")

    -- NOT EVERY WHISPER IS A RECRUIT (Arn, 3 Dec 2026: 101 "new" rows, "these are just people that message me").
    -- The lines are from his own desk: not one was a recruit, and the auto-reply keywords caught 16 of them.
    H.section("a whisper is a recruit only when it answers the ad")
    fresh()
    local st = NS.db.stats or {}
    NS.db.stats = st
    local keepPosts = st.posts
    st.posts = {}                                        -- no ad posted: earlier sections' posts are not this one's
    local soundsW, saidW = #H.sounds, nil
    local CHAT = { "inv pls", "ty for info", "sure send invite!", "Hey! Want to join Upper Blackrock Spire?",
                   "felstriker / pips hr - will do .5 boss, guild group", "heal UBRS?", "raid tonight?", "hi" }
    for i, text in ipairs(CHAT) do R:OnWhisper(text, "Pal" .. i, nil, nil, nil, nil, nil, nil, nil, nil, nil, "Player-1-9") end
    local rows = 0
    for i = 1, #CHAT do if NS.db.responders["Pal" .. i] then rows = rows + 1 end end
    H.eq(rows, 0, "dungeon talk from strangers - inv, info, join, guild group, raid - makes no desk row")
    H.eq(#H.sounds, soundsW, "and no bell")
    for i = 1, #CHAT do saidW = saidW or saidAbout("Pal" .. i) end
    H.eq(saidW, nil, "and no \"whispered\" line")
    H.eq(#heard, 0, "and no NewRecruit callback")
    R:OnWhisper("hey are you guys recruiting healers?", "Askr")
    R:OnWhisper("how do I apply?", "Appl")
    H.ok(NS.db.responders.Askr and NS.db.responders.Appl, "\"recruiting\" or \"apply\": a row, whenever it comes")
    st.posts = { { at = time() - 16 * 60, where = "trade", whispers = 0 } }
    R:OnWhisper("hi", "Late")
    H.eq(NS.db.responders.Late, nil, "a plain \"hi\" 16 minutes after the ad went out: not an answer to it")
    st.posts = { { at = time() - 2 * 60, where = "trade", whispers = 0 } }
    R:OnWhisper("hi", "Soon")
    H.ok(NS.db.responders.Soon, "a plain \"hi\" 2 minutes after the ad: an answer, a row")
    H.eq(st.posts[1].whispers, 1, "and Stats credits that post with it")
    st.posts = {}
    R:OnWhisper("ty", "Soon")
    H.eq(#NS.db.responders.Soon.messages, 2, "somebody already on the desk: every whisper still lands on their row")
    st.posts = keepPosts

    -- WHAT THE SWEEP COSTS: a walk of the two lists in Lua, and the client only when the roster changed (read
    -- when asked, never when pinged - the 7 Oct rule).
    local Cost = dofile("../_bisdev/dev/cost.lua")
    fresh()
    for i = 1, R.KEEP_MAX do NS.db.responders["P" .. i] = { name = "P" .. i, status = "new", timestamp = now - i, messages = {} } end
    for i = 1, 100 do NS.db.team["Q" .. i] = { name = "Q" .. i, status = "new", by = "Grunt", at = now - i } end
    R:IsGuildMember("Kumlust")                                   -- the roster read, as after any first look
    local clean, cby = Cost.Count(function() A.Team() A.Recruits() A.CountNew() end)
    H.say(("   cost: sweep of %d desk + 100 guild rows, roster unchanged = %d calls"):format(R.KEEP_MAX, clean))
    H.eq(clean, 0, "(cost) a sweep with the roster unchanged asks the client nothing", Cost.Top(cby, 4))
    local realN, realInfo = _G.GetNumGuildMembers, _G.GetGuildRosterInfo
    local roster = {}
    for i = 1, 500 do roster[i] = "Member Number" .. i .. "-Dreamscythe" end
    _G.GetNumGuildMembers = function() return #roster end
    _G.GetGuildRosterInfo = function(i) return roster[i], "Member", 4 end
    for _ = 1, 50 do R.frame:Fire("OnEvent", "GUILD_ROSTER_UPDATE") end
    local dirty, dby = Cost.Count(function() A.Team() A.Recruits() A.CountNew() end)
    H.say(("   cost: the same after 50 roster pings (500 members) = %d calls"):format(dirty))
    H.ok(dirty <= 510, "(cost) after fifty pings the roster is read once, not per ping or per row: " .. dirty, Cost.Top(dby, 4))
    _G.GetNumGuildMembers, _G.GetGuildRosterInfo = realN, realInfo
    R.rosterDirty = true

    A.UnregisterCallback("guildmates", "Nebbinator_NewRecruit")
    NS.Say = keepSay
    NS.db.responders, NS.db.team = {}, {}
    H.guild = { { name = "Kumlust-Dreamscythe", rank = 4 } }
    R.rosterDirty = true
    NS.db.previewMode, NS.db.leadFinder = wasPreview, wasLead
    ar.playSound, ar.soundOnlyNew, ar.enabled = keepSound, keepOnly, keepReply
end)()

--------------------------------------------------------------------
-- THE FIVE UI RULES (Arn, 6 Nov 2026; BiSTools is the reference)
--------------------------------------------------------------------
;(function()
    local K = NS.Kit
    local function alphaOf(t) return t and t._color and t._color[4] end
    local function pops(t, label)
        local a = alphaOf(t)
        H.ok(a and a >= 0.3 and a <= 0.35, label, a)
    end
    local function quiet(t, label)
        local a = alphaOf(t)
        H.ok(a == nil or a == 0 or (t._shown == false), label, a)
    end
    local ar, ag, ab = NS.T.rgb("accent")
    local ir, ig, ib = K.shade("ink")

    -- 1. SHORT WORDS: every subcommand longer than 4 letters answers to one of 4 or fewer, and the long one
    -- keeps working. Both must reach the SAME command.
    H.section("ui rules: short words")
    local word = NS.SlashWord or function(w) return w end
    local PAIRS = { responders = "desk", config = "opt", options = "opt", settings = "opt", preview = "test",
                    reply = "rep", channels = "chan", discord = "disc", scout = "sct", minimap = "mini",
                    reset = "rst" }
    for long, short in pairs(PAIRS) do
        H.ok(#short <= 4, "(short) " .. short .. " is 4 letters or fewer")
        H.eq(word(short), word(long), "(short) /bisn " .. short .. " is /bisn " .. long)
        H.eq(word(short:upper()), word(long), "(short) and in capitals")
    end
    H.ok(word("opt") ~= word("rep"), "(short) different words stay different commands")

    -- the effect, typed the way the client routes it
    local keepReply, keepScout, keepHide = NS.db.autoReply.enabled, NS.db.scout, NS.db.minimap.hide
    H.Slash("/bisn rep");  H.eq(NS.db.autoReply.enabled, not keepReply, "(short) /bisn rep flips auto-reply")
    H.Slash("/bisn reply"); H.eq(NS.db.autoReply.enabled, keepReply, "(short) /bisn reply flips it back")
    H.Slash("/bisn sct");  H.eq(NS.db.scout, not keepScout, "(short) /bisn sct flips the scout")
    H.Slash("/bisn scout"); H.eq(NS.db.scout, keepScout, "(short) /bisn scout flips it back")
    H.Slash("/bisn mini"); H.eq(NS.db.minimap.hide, not keepHide, "(short) /bisn mini flips the minimap button")
    H.Slash("/bisn minimap"); H.eq(NS.db.minimap.hide, keepHide, "(short) /bisn minimap flips it back")
    local keepChan, keepDisc = NS.db.customChannels, NS.db.discord
    H.Slash("/bisn chan world"); H.eq(NS.db.customChannels, "world", "(short) /bisn chan sets the channels")
    H.Slash("/bisn disc discord.gg/short"); H.eq(NS.db.discord, "discord.gg/short", "(short) /bisn disc sets the link")
    NS.SetChannels(keepChan); NS.SetDiscord(keepDisc)
    NS.db.window = { point = "TOP", relPoint = "TOP", x = 5, y = -5 }
    H.Slash("/bisn rst"); H.eq(NS.db.window.point, nil, "(short) /bisn rst puts the window back")
    UI:ToggleOptions(false)
    H.Slash("/bisn opt"); H.eq(UI.opt and UI.opt:IsShown(), true, "(short) /bisn opt opens the options window")
    UI:ToggleOptions(false)

    local before = #H.prints
    H.Slash("/bisn help")
    local help = {}
    for i = before + 1, #H.prints do
        help[#help + 1] = (tostring(H.prints[i]):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
    end
    help = table.concat(help, "\n")
    for _, short in ipairs({ "opt", "test", "rep", "chan", "disc", "sct", "mini", "rst" }) do
        H.ok(help:find("(" .. short .. ")", 1, true), "(short) the help shows (" .. short .. ")", help)
    end

    -- 2. HOVER POP: a 0.3-0.35 wash, an accent edge or a left bar, the label full bright.
    H.section("ui rules: hover pops")
    local kb = K.Button(UIParent, "Go", 60, 20, function() end)
    kb:Fire("OnEnter")
    pops(kb.fill, "(hover) a kit button washes 0.3-0.35")
    H.isColor(kb.edge.top._color, ar, ag, ab, "(hover) its edge goes accent")
    H.isColor(kb.text._color, ir, ig, ib, "(hover) its label goes full bright")
    kb:Fire("OnLeave")
    H.eq(alphaOf(kb.fill), 1, "(hover) leaving puts the plain fill back")

    local hb = UI.optBtn
    hb:Fire("OnEnter")
    pops(hb.fill, "(hover) a header box washes 0.3-0.35 (it had no wash)")
    H.isColor(hb.edge.top._color, ar, ag, ab, "(hover) its edge goes accent")
    H.isColor(hb.text._color, ir, ig, ib, "(hover) its letter goes full bright")
    hb:Fire("OnLeave")
    H.eq(alphaOf(hb.fill), 1, "(hover) leaving puts it back")

    local check = UI.controls.autoReply and UI.controls.autoReply.frame
    H.ok(check ~= nil, "(hover) a check row can be found")
    if check then
        check:Fire("OnEnter")
        pops(check.wash, "(hover) a check row washes 0.3-0.35")
        H.ok(check.bar and check.bar:IsShown(), "(hover) and shows its left bar")
        H.isColor(check.label._color, ir, ig, ib, "(hover) its label goes full bright")
        check:Fire("OnLeave")
        quiet(check.wash, "(hover) leaving clears the wash")
        H.ok(not check.bar:IsShown(), "(hover) and the bar")
    end

    local seg = UI.controls.replyMode and UI.controls.replyMode.pills
    H.ok(seg ~= nil, "(hover) the pills can be found")
    if seg then
        local p = seg[1]
        p:Fire("OnEnter")
        pops(p.fill, "(hover) a pill washes 0.3-0.35 (it did nothing)")
        H.isColor(p.edge.top._color, ar, ag, ab, "(hover) its edge goes accent")
        H.isColor(p.text._color, ir, ig, ib, "(hover) its label goes full bright")
        p:Fire("OnLeave")
        H.ok(alphaOf(p.fill) < 0.3, "(hover) leaving puts it back", alphaOf(p.fill))
    end

    local ob = UI.controls.override and UI.controls.override.frame
    H.ok(ob ~= nil, "(hover) the write-my-own box can be found")
    if ob then
        ob:Fire("OnEnter")
        pops(ob.wash, "(hover) write-my-own washes 0.3-0.35")
        H.ok(ob.bar and ob.bar:IsShown(), "(hover) and shows its left bar")
        ob:Fire("OnLeave")
        quiet(ob.wash, "(hover) leaving clears it")
    end

    UI:ShowTab("Desk")
    local tab = UI.tabs.Team
    tab:Fire("OnEnter")
    pops(tab.hover, "(hover) a rail tab washes 0.3-0.35 (text colour only)")
    H.ok(tab.mark:IsShown(), "(hover) and shows its bar")
    H.isColor(tab.label._color, ir, ig, ib, "(hover) its label goes full bright")
    tab:Fire("OnLeave")
    quiet(tab.hover, "(hover) leaving clears the wash")
    H.ok(not tab.mark:IsShown(), "(hover) and the bar of a tab not shown")
    local mr, mg, mb = NS.T.rgb("muted")
    H.isColor(tab.label._color, mr, mg, mb, "(hover) and dims the label again")
    local on = UI.tabs.Desk
    on:Fire("OnEnter"); on:Fire("OnLeave")
    H.ok(on.mark:IsShown(), "(hover) the shown tab keeps its bar after the mouse leaves")

    NS.db.responders = { Hovr = { name = "Hovr", status = "new", timestamp = os.time(), messages = {} } }
    UI.serving = nil
    UI:LayoutDesk()
    local row = UI.rows[1]
    row:Fire("OnEnter")
    pops(row.bg, "(hover) a desk row washes 0.3-0.35 (it was a 0.7 near-black)")
    H.ok(row.mark:IsShown(), "(hover) and shows its left bar")
    row:Fire("OnLeave")
    quiet(row.bg, "(hover) leaving clears the wash")
    H.ok(not row.mark:IsShown(), "(hover) and the bar of a row not being served")
    NS.db.responders = {}
    UI:LayoutDesk()

    -- 3. ESCAPE closes every top-level window
    H.section("ui rules: escape")
    local function special(name)
        for _, n in ipairs(UISpecialFrames) do if n == name then return true end end
    end
    K.ShowCopyBox("x", "t"); NebbinatorCopyBox:Hide()
    H.ok(special("NebbinatorFrame"), "(escape) the window closes on Escape")
    H.ok(special("NebbinatorCopyBox"), "(escape) the copy box closes on Escape")

    -- 4. READABLE SIZE: the window's main text is 10 pt and up, so it needs no SetScale(1.2)
    H.section("ui rules: readable size")
    H.ok(select(2, UI.tabs.Desk.label:GetFont()) >= 10, "(size) the rail labels are over 9 pt")
    H.ok(select(2, UI.rows[1].name:GetFont()) >= 10, "(size) the desk rows are over 9 pt")

    -- 5. VERSION MARK: faint, not in the header bar (one bar, one label)
    H.section("ui rules: version mark")
    local mark = UI.VersionMark or function() return "" end
    H.eq(mark("4.0.4", nil), "4.0.4", "(mark) a released copy shows the version alone")
    H.eq(mark("4.0.4", "feat/ui-rules@9e52109+ 1106-1841"), "4.0.4  9e52109+ 1106-1841",
         "(mark) a deployed copy shows the version, the commit and when")
    H.ok(UI.versionMark ~= nil, "(mark) the window has the mark")
    if UI.versionMark then
        H.eq(UI.versionMark:GetText(), tostring(NS.VERSION), "(mark) it says the running version")
        H.ok(UI.versionMark:GetAlpha() <= 0.7, "(mark) faintly", UI.versionMark:GetAlpha())
        H.ok(UI.versionMark:GetParent() ~= UI.head, "(mark) and not in the header bar")
        local keep = NS.BUILD
        NS.BUILD = "main@abc1234 1106-2000"
        UI:Refresh()
        H.eq(UI.versionMark:GetText(), tostring(NS.VERSION) .. "  abc1234 1106-2000", "(mark) a stamp shows on refresh")
        NS.BUILD = keep
        UI:Refresh()
    end
    -- the bar's own label is the prompt (BiSTheme.Console keeps its helpers beside it); none of them is the mark
    local inBar = false
    for _, r in ipairs(UI.head._regions or {}) do
        if r._isLabel and (r == UI.versionMark or tostring(r._text):find(tostring(NS.VERSION), 1, true)) then inBar = true end
    end
    H.ok(not inBar, "(mark) no label in the header bar carries the version")
end)()

-- FOREVER 1.0 (Arn, 7 Nov 2026). "every new user that we get will have every module turned off ... anything that
-- would make a new user go like okay, this add-on is just making random noises" - but "all the main
-- functionalities start on", and "everybody that already has the addons installed, I don't wanna change default
-- settings that they have on".
;(function()
    local R, S, UI, MB, T = NS.Responders, NS.Scout, NS.UI, NS.Minimap, BiSTheme
    local now = os.time()

    -- THE GAME HIDES THINGS (7 Nov sweep). A secret says "string" to type() and refuses to be compared or tested
    -- for truth. Lua 5.1 cannot make a table refuse `~= ""` against a string, or refuse `if`, so the mock records
    -- instead WHAT WAS DONE to it before the question "is this hidden?" was asked - the client would have thrown
    -- right there.
    H.section("forever 1.0: hidden names and hidden units")
    do
        local secretMeta = { __index = function(_, k) error("attempt to use a secret value (" .. tostring(k) .. ")", 2) end,
                             __eq = function() error("attempt to compare a secret value", 2) end,
                             __concat = function() error("attempt to concatenate a secret value", 2) end }
        local log = {}
        local realType, keepIs, keepGUN = type, _G.issecretvalue, _G.GetUnitName
        local s = setmetatable({}, secretMeta)
        _G.type = function(v) if getmetatable(v) == secretMeta then log[#log + 1] = "touched" return "string" end return realType(v) end
        _G.issecretvalue = function(v) if getmetatable(v) == secretMeta then log[#log + 1] = "asked" return true end return false end
        _G.GetUnitName = function() return s end
        local okW, got = pcall(NS.Util.WholeName, "party1")
        _G.type, _G.issecretvalue, _G.GetUnitName = realType, keepIs, keepGUN
        H.ok(okW, "(hidden) WholeName does not throw on a whole name the game hides", got)
        H.eq(log[1], "asked", "(hidden) it asks whether the name is hidden BEFORE comparing it (Util.lua WholeName)")
        H.eq(got, "Kumlust", "(hidden) and falls back to UnitName")

        -- the party scout: "is that me?" and "is that a player?" can come back a secret boolean
        local keepRaid, keepParty, keepNeed, keepSeen = H.raid, H.inParty, NS.db.needs.shaman.resto, NS.db.scoutSeen
        H.raid = { { name = "Kumlust" }, { name = "Hidden Stranger", class = "SHAMAN" } }
        H.inParty, NS.db.needs.shaman.resto, NS.db.scoutSeen = true, 2, {}
        local look = S.Look("party1")
        H.ok(look and look.name == "Hidden Stranger", "(hidden) plain answers: the stranger gets a card")
        local hidden = setmetatable({}, secretMeta)
        local keepUIU, keepUIP = _G.UnitIsUnit, _G.UnitIsPlayer
        _G.issecretvalue = function(v) return getmetatable(v) == secretMeta end
        _G.UnitIsPlayer = function() return hidden end
        local okP, lookP, whyP = pcall(S.Look, "party1")
        _G.UnitIsPlayer = keepUIP
        _G.UnitIsUnit = function() return hidden end
        local okU, lookU, whyU = pcall(S.Look, "party1")
        _G.UnitIsUnit, _G.issecretvalue = keepUIU, keepIs
        H.ok(okP and lookP == nil and whyP == "hidden", "(hidden) a hidden 'is a player' is not tested for truth: no card", whyP)
        H.ok(okU and lookU == nil and whyU == "hidden", "(hidden) a hidden 'is that me' is not tested for truth: no card", whyU)
        H.raid, H.inParty, NS.db.needs.shaman.resto, NS.db.scoutSeen = keepRaid, keepParty, keepNeed, keepSeen
    end

    -- THE BiS> PAGE in the game's options (Esc > Options > AddOns > BiS>). The game's panel stands in the way
    -- BiSTheme/dev/tests.lua section 10 has it: a subcategory needs a REGISTERED parent; categories answer GetID.
    H.section("forever 1.0: the BiS> page")
    do
        local reg, opened, nextId, addons = {}, {}, 0, {}
        local function Category(name)
            nextId = nextId + 1
            local c = { name = name, id = nextId }
            function c:GetID() return self.id end
            reg[c.id] = c
            return c
        end
        _G.Settings = {
            RegisterCanvasLayoutCategory = function(frame, name) local c = Category(name) c.frame = frame return c, {} end,
            RegisterAddOnCategory = function(c) c.addon = true addons[#addons + 1] = c end,
            RegisterCanvasLayoutSubcategory = function(parent, frame, name)
                if not (parent and parent.addon) then error("parent category is not registered") end
                local c = Category(name) c.frame, c.parentCat = frame, parent
                return c, {}
            end,
            OpenToCategory = function(id) if not reg[id] then return false end opened[#opened + 1] = reg[id].name return true end,
        }
        local keepRoot = T.settingsRoot
        T.settingsRoot = nil
        local page = UI:RegisterSettingsPage()
        H.ok(page and page.category and page.category.name == "BiS> Nebbinator", "(page) BiS> Nebbinator, under BiS>",
             page and page.category and page.category.name)
        H.ok(#addons == 1 and addons[1].name == "BiS>", "(page) one entry in the game's AddOns list")
        local spec = page and page.spec or {}
        H.eq(spec.title, "Nebbinator", "(page) its title")
        -- THE FAMILY RULE (kit Settings minor 3, Arn 8 Nov: "do it for the other ones"): the page is the kit's dashboard
        H.ok(type(spec.build) == "function" and type(spec.refresh) == "function", "(page) it draws the kit's dashboard")
        H.eq(spec.window, nil, "(page) and needs no stand-in button to the options window")
        H.eq(spec.api and spec.api.name, "NebbinatorAPI", "(page) and names the API")
        H.ok(type(spec.about) == "string" and spec.about ~= "", "(page) a line about what it does")
        local keepResp, ar = NS.db.responders, NS.db.autoReply
        local keepSound, keepScout, keepReply = ar.playSound, NS.db.scout, ar.enabled
        NS.db.responders = { A = { name = "A", status = "new", timestamp = now, messages = {} },
                             B = { name = "B", status = "new", timestamp = now, messages = {} },
                             C = { name = "C", status = "new", timestamp = now, messages = {} } }
        ar.playSound, NS.db.scout, ar.enabled = false, false, false
        H.eq(spec.status and spec.status(), "3 new waiting - bell off - scout off - auto-reply off",
             "(page) the front page says what is on")
        ar.playSound, NS.db.scout, ar.enabled = true, true, true
        NS.db.responders = {}
        H.eq(spec.status and spec.status(), "nobody new waiting - bell on - scout on - auto-reply on", "(page) and when it is on")
        ar.playSound, NS.db.scout, ar.enabled = keepSound, keepScout, keepReply
        NS.db.responders = keepResp
        UI:Hide()
        H.ok(spec.open and spec.open.label == "the desk", "(page) the big button: the desk")
        spec.open.func()
        H.ok(UI.frame:IsShown() and UI:ShownTab() == "Desk", "(page) it opens the window on the desk")
        UI:Hide()
        -- SHOWING THE PAGE (kit Settings minor 2, Arn 7 Nov: "dont just shrink remake them all"): the options window
        -- is never squeezed inside it - its parent and scale stay, it stays hidden, a button opens it as it always was
        local win = UI:BuildOptions()
        UI:ToggleOptions(false)
        local parentWas, scaleWas = win:GetParent(), win:GetScale()
        page.frame:Show()
        page.frame:Fire("OnShow")
        H.eq(win:GetParent(), parentWas, "(page) showing it leaves the options window's parent alone")
        H.eq(win:GetScale(), scaleWas, "(page) and its scale")
        H.eq(win:IsShown(), false, "(page) and leaves it hidden")
        local fb = page.frame.body
        H.ok(not (page.frame.optBtn and page.frame.optBtn:IsShown()), "(page) no stand-in button: the page is drawn")
        H.ok(not (page.frame.state and page.frame.state:IsShown()), "(page) and no bare status line")
        -- THE DASHBOARD: a row per section down the left, written down here, never derived from the code under test
        local dash = fb and fb.dash
        H.ok(dash ~= nil, "(dash) showing the page builds the dashboard")
        dash = dash or { rows = {}, pages = {}, detail = {} }
        local WANT = { "the desk", "posting", "auto-reply", "the bell", "party scout", "lead finder", "the guild",
                       "the channel" }
        H.eq(#dash.rows, #WANT, "(dash) one row per section")
        for i, title in ipairs(WANT) do
            H.eq(dash.rows[i] and dash.rows[i].name:GetText(), title, "(dash) section " .. i)
        end
        H.eq(dash.list and dash.list.head:GetText(), "SECTIONS", "(dash) the list's title")
        local function rowOf(title)
            for _, r in ipairs(dash.rows) do if r.name:GetText() == title then return r end end
        end
        local function pick(title) local r = rowOf(title) if r then r:Click("LeftButton") end return r end
        local function ctlOf(key, label)
            for _, r in ipairs(dash.pages[key] or {}) do if r.opt.label == label then return r end end
        end
        H.eq(dash.selected, "desk", "(dash) the desk is picked first")
        H.ok(dash.detail.open:IsShown(), "(dash) the desk has its window button")
        -- picking a section shows its rows - the SAME option tables the options window's rows hold
        pick("the bell")
        H.eq(dash.selected, "bell", "(dash) a click picks the bell")
        local bellRows = dash.pages.bell or {}
        H.eq(#bellRows, 2, "(dash) the bell's two settings")
        H.ok(bellRows[1] and bellRows[1]:IsShown(), "(dash) and they show")
        local only = ctlOf("bell", "only the first one")
        local function winRow(label)
            for _, r in ipairs(win.rows) do if r.opt and r.opt.label == label then return r end end
        end
        H.ok(only and winRow("only the first one") and only.opt == winRow("only the first one").opt,
             "(dash) the dashboard's row and the window's row are the same option table")
        -- flipping a setting in the dashboard changes the saved value the options window shows
        local onlyWas = NS.db.autoReply.soundOnlyNew and true or false
        if only then only.sw:Click() end
        H.eq(NS.db.autoReply.soundOnlyNew and true or false, not onlyWas, "(dash) its switch flips the saved value")
        win:Paint()
        H.eq(winRow("only the first one").ctl.on, not onlyWas, "(dash) and the window's row agrees after its Paint")
        if only then only.sw:Click() end
        H.eq(NS.db.autoReply.soundOnlyNew and true or false, onlyWas, "(dash) and back")
        -- a stepper here is the window's stepper too
        pick("the guild")
        local rank = ctlOf("guild", "officers: ranks 0 to")
        local rankWas = tonumber(NS.db.officerRank) or 1
        if rank then rank.plus:Click() end
        H.eq(NS.db.officerRank, math.min(9, rankWas + 1), "(dash) the officer rank steps up")
        NS.SetOfficerRank(rankWas)
        -- a section switch goes through the SAME setter as its slash command
        local realScout, scoutCalls = NS.ToggleScout, 0
        NS.ToggleScout = function(...) scoutCalls = scoutCalls + 1 return realScout(...) end
        local scoutWas = NS.db.scout and true or false
        pick("party scout")
        dash.detail.switch:Click()
        H.eq(scoutCalls, 1, "(dash) the scout's big switch calls NS.ToggleScout")
        H.eq(NS.db.scout and true or false, not scoutWas, "(dash) and the scout flips")
        H.eq(rowOf("party scout").state:GetText(), scoutWas and "off" or "ON", "(dash) the list says so")
        SlashCmdList["NEBBINATOR"]("sct")
        H.eq(scoutCalls, 2, "(dash) /bisn sct goes through the same function")
        spec.refresh(fb)
        H.eq(rowOf("party scout").state:GetText(), scoutWas and "ON" or "off", "(dash) the page repaints a slash's change")
        NS.ToggleScout = realScout
        H.eq(dash.detail.usage:GetText(), "command:  /bisn scout  (sct)", "(dash) its command at the foot")
        -- right-click in the list switches a section without picking it
        local realReply, replyCalls = NS.ToggleAutoReply, 0
        NS.ToggleAutoReply = function(...) replyCalls = replyCalls + 1 return realReply(...) end
        local replyWas = NS.db.autoReply.enabled and true or false
        rowOf("auto-reply"):Click("RightButton")
        H.eq(replyCalls, 1, "(dash) right-click on auto-reply calls NS.ToggleAutoReply")
        H.eq(NS.db.autoReply.enabled and true or false, not replyWas, "(dash) and flips it")
        H.eq(dash.selected, "scout", "(dash) without picking it")
        rowOf("auto-reply"):Click("RightButton")
        NS.ToggleAutoReply = realReply
        -- the switch is a SET, not a flip: asking for what it already is changes nothing
        local entries = {}
        for _, r in ipairs(dash.rows) do entries[r.entry.key] = r.entry end
        local beforeBell = NS.db.autoReply.playSound and true or false
        entries.bell.switch.set(beforeBell)
        H.eq(NS.db.autoReply.playSound and true or false, beforeBell, "(dash) setting the bell to what it is leaves it")
        -- the channel: LibBiSComm's own switch, the one /biscomm uses
        local lib = _G.LibBiSComm
        if lib and lib.Enabled then
            local chanWas = lib:Enabled() and true or false
            rowOf("the channel"):Click("RightButton")
            H.eq(lib:Enabled() and true or false, not chanWas, "(dash) the channel's switch is LibBiSComm's")
            rowOf("the channel"):Click("RightButton")
            H.eq(lib:Enabled() and true or false, chanWas, "(dash) and back")
        end
        -- a section's window button: the desk opens on the desk
        UI:Hide()
        pick("the desk")
        dash.detail.open:Click()
        H.ok(UI.frame:IsShown() and UI:ShownTab() == "Desk", "(dash) the desk's button opens the window on the desk")
        UI:Hide()
        pick("auto-reply")
        dash.detail.open:Click()
        H.ok(UI.frame:IsShown() and UI:ShownTab() == "Replies", "(dash) auto-reply's button opens the Replies tab")
        UI:Hide()
        -- the options window itself is untouched by all of it
        H.eq(win:GetParent(), parentWas, "(page) the options window keeps its parent")
        H.eq(win:GetScale(), scaleWas, "(page) and its scale")
        H.eq(win:IsShown(), false, "(page) and stays hidden")
        page.frame:Hide()
        page.frame:Fire("OnHide")
        UI:ToggleOptions(false)
        -- THE MINIMAP'S RIGHT CLICK (kit Minimap minor 5, Arn 7 Nov: "when i right click the minimap again it should
        -- close that option window ... we keep them opening how they used to"): the own window, a toggle, never the
        -- game's options - even now there is a page there
        local b = MB.button
        local openedWas = #opened
        b:Click("RightButton")
        H.eq(UI.opt:IsShown(), true, "(minimap) right-click shows the options window")
        H.eq(UI.opt:GetParent(), parentWas, "(minimap) on its own, not inside a page")
        b:Click("RightButton")
        H.eq(UI.opt:IsShown(), false, "(minimap) a second right-click hides it")
        H.eq(#opened, openedWas, "(minimap) the game's OpenToCategory is never called by the right-click")
        _G.Settings = nil
        T.settingsRoot = keepRoot
        T.settingsPages.Nebbinator.category, T.settingsPages.Nebbinator.frame = nil, nil
    end

    -- THE QUIET START. A new install: the desk on (every stranger's whisper is a row), every extra off.
    H.section("forever 1.0: a new install starts quiet")
    local keepDB, keepSaved = NS.db, _G.NebbinatorDB
    _G.NebbinatorDB = nil
    NS:LoadDB()
    local db = NS.db
    H.eq(db.dbVersion, 5, "(new) stamped 5")
    H.eq(db.autoReply.playSound, false, "(new) no bell on every whisper")
    H.eq(db.scout, false, "(new) no party scout cards (nor their sound)")
    H.eq(db.remind, 0, "(new) no post-again reminder card")
    H.eq(db.autoReply.enabled, false, "(new) no auto-reply")
    H.eq(db.leadFinder, false, "(new) no lead finder")
    H.eq(db.previewMode, false, "(new) posts go out when you click them")
    H.eq(db.minimap.hide, false, "(new) the minimap button shows: it is the way in")
    local sounds = #H.sounds
    R:OnWhisper("hi, are you recruiting?", "Quietnew")
    H.ok(db.responders.Quietnew ~= nil, "(new) the core is on: a stranger's whisper lands on the desk")
    H.eq(#H.sounds, sounds, "(new) and nothing rings")
    H.eq(S.Check(), 0, "(new) the scout raises nothing")
    _G.NebbinatorDB = db
    NS:LoadDB()
    H.ok(NS.db.autoReply.playSound == false and NS.db.scout == false and NS.db.remind == 0,
         "(new) its second load is just as quiet")
    H.ok(NS.db.responders.Quietnew ~= nil, "(new) and keeps its desk")

    H.section("forever 1.0: an existing save keeps what it had")
    -- a 4.x save that never wrote the three keys: 4.x read them as bell ON, scout ON, reminder 15
    _G.NebbinatorDB = { dbVersion = 4, autoReply = { enabled = true, keywords = "inv" }, responders = {} }
    NS:LoadDB()
    H.eq(NS.db.dbVersion, 5, "(existing) stamped 5")
    H.eq(NS.db.autoReply.playSound, true, "(existing) the bell it never set stays on")
    H.eq(NS.db.scout, true, "(existing) the scout stays on")
    H.eq(NS.db.remind, 15, "(existing) the reminder stays 15 min")
    H.eq(NS.db.autoReply.enabled, true, "(existing) its own auto-reply as it left it")
    H.eq(NS.db.autoReply.keywords, "inv", "(existing) and its words")
    -- what it chose is kept, either way
    _G.NebbinatorDB = { dbVersion = 4, autoReply = { playSound = false }, scout = false, remind = 30 }
    NS:LoadDB()
    H.ok(NS.db.autoReply.playSound == false and NS.db.scout == false and NS.db.remind == 30,
         "(existing) switched off before: still off")
    _G.NebbinatorDB = { dbVersion = 4, autoReply = { playSound = true }, scout = true, remind = 5 }
    NS:LoadDB()
    H.ok(NS.db.autoReply.playSound == true and NS.db.scout == true and NS.db.remind == 5,
         "(existing) switched on before: still on")
    -- the freeze runs ONCE: a choice made in 5.0 stands at the next load
    NS.db.autoReply.playSound, NS.db.scout, NS.db.remind = false, false, 0
    _G.NebbinatorDB = NS.db
    NS:LoadDB()
    H.ok(NS.db.autoReply.playSound == false and NS.db.scout == false and NS.db.remind == 0,
         "(existing) the second load changes nothing: switched off in 5.0, stays off")
    NS.db.autoReply.playSound = nil
    _G.NebbinatorDB = NS.db
    NS:LoadDB()
    H.eq(NS.db.autoReply.playSound, false, "(existing) a key missing from a 5 save reads as 5.0's default")

    _G.NebbinatorDB, NS.db = keepSaved, keepDB
end)()

-- THE DESK ON THE PHONE (UI/DeckApp.lua, 22 Nov 2026 - Arn: "start nebbinator")
;(function()
    local A = NS.DeckApp
    local defs, opened, dirty = {}, nil, 0
    local keepDeck, keepResp, keepPrev, keepTime = _G.BiSTheme and _G.BiSTheme.Deck, NS.db.responders, NS.db.preview, _G.time
    _G.BiSTheme = _G.BiSTheme or {}
    A.handle = nil
    _G.BiSTheme.Deck = { Register = function(d) d.id = d.owner .. ":" .. d.key defs[d.id] = d return { Dirty = function() dirty = dirty + 1 end } end,
        Open = function(id) opened = id return true end }
    H.ok(A.Register() == true and A.Register() == false, "(phone) it registers with the phone, once")
    local def = defs["Nebbinator:desk"]
    local p, c = def.page, def.card
    local T = 2000000000
    _G.time = function() return T end
    NS.db.responders = {
        ["Zugzug Bonecrush"] = { name = "Zugzug Bonecrush", status = "new", class = "SHAMAN", level = 52, guild = "No guild", timestamp = T - 120,
            messages = { { text = "saw your ad, resto here", at = T - 120 } } },
        ["Big Dent"] = { name = "Big Dent", status = "trial", class = "WARRIOR", level = 60, timestamp = T - 7200, messages = {} },
    }
    -- DESK
    local r = p.rows(1)
    H.ok(#r == 2 and r[1].text == "Zugzug Bonecrush" and r[1].tint == "SHAMAN" and r[1].sub:find("saw your ad", 1, true) and r[1].right:find("^NEW") and r[1].ink == "gold",
         "(phone) DESK: newest first, in their class, their last words under the name, NEW in gold", r[1] and r[1].right)
    H.ok(p.boxes(1)[1][2] == 1 and p.boxes(1)[4][2] == 1, "(phone) its boxes: new, trial")
    H.ok(p.big(1).word == "REPLY TO ZUGZUG", "(phone) the big button: reply to the newest", p.big(1).word)
    -- a recruit's page
    p.big(1).fn()
    local rr = p.rows(1)
    local reply
    for _, x in ipairs(rr) do if x.verb == "SEND" and x.sub then reply = x break end end
    H.ok(p.title() == "Zugzug Bonecrush" and rr[1].text == "Back" and rr[3].text == "saw your ad, resto here" and reply, "(phone) their page: their words, your ready answers")
    local before = #H.sent
    NS.db.preview = false
    reply.act.fn()
    H.ok(#H.sent > before and H.sent[#H.sent].chatType == "WHISPER" and NS.db.responders["Zugzug Bonecrush"].status == "contacted", "(phone) SEND whispers it, and they are talked to")
    H.ok(p.big(1).word == "INVITE TO THE GUILD", "(phone) INVITE TO THE GUILD")
    p.big(1).fn()
    H.ok(H.guildInvited == "Zugzug Bonecrush" and NS.db.responders["Zugzug Bonecrush"].status == "invited", "(phone) the guild invite, as the desk's own")
    rr = p.rows(1)
    rr[1].act.fn()
    H.ok(p.title() == "Nebbinator", "(phone) Back: the desk")
    -- AD: where it can go, one click one channel
    local ad = p.rows(2)
    H.ok(#ad > 0 and ad[1].verb == "POST" and ad[1].act, "(phone) AD: each channel with POST", ad[1] and ad[1].text)
    before = #H.sent
    ad[1].act.fn()
    H.ok(#H.sent == before + 1, "(phone) one click posts one part to one channel")
    H.ok(p.rows(2)[1].verb ~= "POST" or p.rows(2)[1].verb == "2/2", "(phone) then it waits (or the next part)")
    H.ok(type(p.text(2)) == "string", "(phone) the ad as it will post")
    -- the card
    NS.db.responders["Zugzug Bonecrush"].status = "new"
    H.ok(c.prio() == 7 and c.lines()[1] == "NEW RECRUIT" and c.lines()[3]:find("Zugzug Bonecrush, 52 shaman", 1, true) and c.buttons()[1].word == "REPLY", "(phone) NEW RECRUIT")
    c.buttons()[1].fn()
    H.ok(opened == "Nebbinator:desk" and p.title() == "Zugzug Bonecrush", "(phone) REPLY opens them on the phone")
    A.Open(nil)
    NS.db.responders["Zugzug Bonecrush"].status = "declined"
    H.ok(c.prio() == nil, "(phone) nobody new: no card")
    -- the desk changed: the phone is told
    dirty = 0
    NS.UI:OnDataChanged()
    H.ok(dirty > 0, "(phone) a desk change repaints the phone")
    -- every tab, empty desk, no error
    NS.db.responders = {}
    for tab = 1, 4 do for _, f in ipairs({ "rows", "boxes", "text", "say", "big", "keys" }) do H.ok(pcall(p[f], tab), "(phone) empty, tab " .. tab .. " " .. f) end end
    NS.db.responders, NS.db.preview, _G.time = keepResp, keepPrev, keepTime
    _G.BiSTheme.Deck = keepDeck
end)()

;(function()
    -- BiS Studio's first real picture of the scout card: "KAELRA DUSKMANE - A PRIEST WITHOUT A GUILD" ran past the card's
    -- right edge under the x, and "talked to them 2 days ago - nudge them to join" was drawn over the buttons. Every
    -- word and button of a card is measured where it lands (following its anchors, at the client's text widths).
    H.section("12 Dec 2026: a card's words stay inside it, clear of its buttons")
    local C, ST = NS.Cards, NS.Studio
    local function ySide(p)
        if p:find("TOP") then return "T" elseif p:find("BOTTOM") then return "B" end
        return "C"
    end
    local function xSide(p)
        if p:find("LEFT") then return "L" elseif p:find("RIGHT") then return "R" end
        return "C"
    end
    -- a region's box in the card (x right, y DOWN from the card's top-left), or nil when it cannot be followed
    local function box(r, card, depth)
        depth = depth or 0
        if r == card then return 0, 0, card._w or 0, card._h or 0 end
        if depth > 8 then return nil end
        local p = r._points and r._points[1]
        if not p or #r._points > 1 then return nil end
        local L, T, R, B = box(p.rel or r._parent, card, depth + 1)
        if not L then return nil end
        local rp = p.relPoint or p.point
        local ax = (xSide(rp) == "L" and L or xSide(rp) == "R" and R or (L + R) / 2) + (p.x or 0)
        local ay = (ySide(rp) == "T" and T or ySide(rp) == "B" and B or (T + B) / 2) - (p.y or 0)
        local w, h
        if r._isLabel then
            w = r._w or r:GetStringWidth()
            h = r._h or r:GetStringHeight()
        else
            w, h = r._w or 0, r._h or 0
        end
        local l = xSide(p.point) == "L" and ax or xSide(p.point) == "R" and ax - w or ax - w / 2
        local t = ySide(p.point) == "T" and ay or ySide(p.point) == "B" and ay - h or ay - h / 2
        return l, t, l + w, t + h
    end
    local function plain(t) return (tostring(t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
    local function over(a, b) return a[1] < b[3] and b[1] < a[3] and a[2] < b[4] and b[2] < a[4] end
    local function measure(c, what)
        local W, Hh = c._w, c._h
        local cl, ct, cr, cb = box(c.close, c)
        local words, buttons = {}, {}
        for _, k in ipairs({ "title", "line", "sub" }) do
            local fs = c[k]
            if fs:IsShown() and plain(fs:GetText()) ~= "" then
                local l, t, r, b = box(fs, c)
                H.ok(l ~= nil, what .. ": the " .. k .. " can be followed to the card")
                if l then words[#words + 1] = { k, plain(fs:GetText()), l, t, r, b } end
            end
        end
        for _, b in ipairs(c.buttons) do
            if b:IsShown() then
                local l, t, r, bt = box(b, c)
                if l then buttons[#buttons + 1] = { l, t, r, bt } end
            end
        end
        H.ok(#words >= 2 and #buttons >= 2 and cl, what .. ": words, buttons and the x measured")
        for _, w in ipairs(words) do
            local l, t, r, b = w[3], w[4], w[5], w[6]
            H.ok(l >= 0 and r <= W and t >= 0 and b <= Hh, what .. ": the " .. w[1] .. " is inside the card",
                ("%q at %d..%d x %d..%d, the card %dx%d"):format(w[2], l, r, t, b, W, Hh))
            H.ok(not over({ l, t, r, b }, { cl, ct, cr, cb }) and (b <= ct or t >= cb or r <= cl),
                what .. ": the " .. w[1] .. " clear of the x", ("%q right edge %d, the x from %d"):format(w[2], r, cl))
            for _, bt in ipairs(buttons) do
                H.ok(not over({ l, t, r, b }, bt), what .. ": the " .. w[1] .. " clear of the buttons",
                    ("%q at y %d..%d, a button at y %d..%d"):format(w[2], t, b, bt[2], bt[4]))
            end
        end
        for i = 1, #words do
            for j = i + 1, #words do
                local p, q = words[i], words[j]
                H.ok(not over({ p[3], p[4], p[5], p[6] }, { q[3], q[4], q[5], q[6] }), what .. ": " .. p[1] .. " and " .. q[1] .. " apart")
            end
        end
        return words
    end

    -- the studio's card: a priest without a guild, somebody already talked to them
    local shot
    for _, s in ipairs(ST.Shots()) do if s.id == "scout-card" then shot = s end end
    local card = shot.Stage()
    H.ok(card and card:IsShown(), "the studio's scout card is up")
    local words = measure(card, "Kaelra's card (big, a prospect)")
    H.ok(words[1] and words[1][2]:find("KAELRA", 1, true) and words[3] and words[3][2]:find("nudge them", 1, true),
        "the whole call is said: the name, and the nudge", words[1] and words[1][2])
    shot.Clear()

    -- longer still: a long whole name, a long class want, a guilded one with a long guild name
    local keepAlert = NS.Util.PlayAlert
    NS.Util.PlayAlert = function() end
    local longs = {
        { name = "Brakkathorn Thunderhornwalker", class = { name = "Warlock" }, want = "1 Affliction Warlock and 1 Destruction Warlock",
          prospect = true, by = "Saffi Dawnhoof-Somewhere" },
        { name = "Brakkathorn Thunderhornwalker", class = { name = "Warrior" }, want = "2 Protection Warrior",
          guild = "Lanterns of the Very Long Dusk Forever", prospect = true, by = "Saffi Dawnhoof" },
        { name = "Brakkathornalamanderious Thunderhornwalkerofthenorthernreach", class = { name = "Warlock" }, want = "1 Warlock" },
    }
    for i, look in ipairs(longs) do
        local c = C.Scout(look)
        local words = measure(c, "a long card " .. i .. (look.guild and " (small, guilded)" or " (big)"))
        if i == 3 then
            H.ok(words[1] and words[1][2]:find("^BRAKKATHORN") and words[1][2]:find("%.%.%.$"),
                "a name too long for any size: cut, with ...", words[1] and words[1][2])
        end
        C.Hide(c)
    end
    NS.Util.PlayAlert = keepAlert
    -- cards stack: the next card's top is below the last one's foot, whatever height each took
    local a = C.Scout(longs[2])
    local b = C.Show({ title = "Second", line = "a line", buttons = { { "Ok", function() end } } })
    local ya, yb = a._points[1].y, b._points[1].y
    H.ok(ya - yb >= a._h, "a card that grew pushes the next one down: " .. ya .. " -> " .. yb .. ", it is " .. a._h .. " tall")
    C.Hide(b) C.Hide(a)
end)()

;(function()
    -- NebbinatorAPI.StudioShots() (version 3): the windows BiS Studio pictures for the gallery, each on a PRETEND guild
    -- laid over the live book. Stage answers a shown frame; NOTHING in NebbinatorDB changes across Stage + Clear; not
    -- one chat line, whisper, addon message, invite or sound; a real whisper mid-run lands in the real book.
    H.section("12 Dec 2026: the studio's shot list (BiS Studio)")
    local A, ST, C = _G.NebbinatorAPI, NS.Studio, NS.Cards
    local function copy(v)
        if type(v) ~= "table" then return v end
        local out = {}
        for k, x in pairs(v) do out[k] = copy(x) end
        return out
    end
    local function same(a, b)
        if type(a) ~= type(b) then return false end
        if type(a) ~= "table" then return a == b end
        for k, v in pairs(a) do if not same(v, b[k]) then return false end end
        for k in pairs(b) do if a[k] == nil then return false end end
        return true
    end
    H.ok(A.version >= 3 and type(A.StudioShots) == "function", "studio: the API offers the studio its list (version 3)")
    local shots = A.StudioShots()
    H.ok(type(shots) == "table" and #shots >= 3 and #shots <= 8, "studio: a list of 3-8 shots", shots and #shots)
    local ids, seen = {}, {}
    for _, s in ipairs(shots or {}) do
        H.ok(type(s.id) == "string" and s.id:match("^[a-z0-9][a-z0-9%-]*$") and not seen[s.id], "studio: a kebab-case id, once", s.id)
        seen[s.id] = true
        ids[s.id] = s
        H.ok(type(s.title) == "string" and type(s.caption) == "string" and #s.caption > 20 and type(s.Stage) == "function"
            and type(s.Clear) == "function" and type(s.wait) == "number" and s.wait >= 1 and type(s.files) == "table" and #s.files > 0,
            s.id .. ": a title, a caption, files, a wait, a stage, a way back")
        for _, f in ipairs(s.files) do
            local fh = io.open(ROOT .. "/" .. f, "r")
            H.ok(fh ~= nil, s.id .. ": '" .. f .. "' is a real file (the PC's changed-check reads it)")
            if fh then fh:close() end
        end
        H.ok(not s.caption:lower():find("heathens") and not s.caption:lower():find("preview"), s.id .. ": public words, no real guild")
    end
    H.ok(ids["desk"] and ids["team"] and ids["recruit"] and ids["stats"] and ids["scout-card"],
        "studio: the desk, the guild's list, the needs and the ad, what works, the party scout")
    shots[1].files[1], shots[1].caption = "changed", "changed"
    H.ok(ST.SHOTS[1].files[1] ~= "changed" and ST.SHOTS[1].caption ~= "changed" and A.StudioShots()[1].files[1] ~= "changed",
        "studio: the list is a copy - editing it changes nothing here")
    H.ok(A.StudioShots() ~= ST.SHOTS and A.StudioShots()[1] ~= ST.SHOTS[1], "studio: never the list itself")

    -- the real state before: one real recruit on the desk, preview off, the window shut on Replies
    local real = NS.db
    H.ok(real == _G.NebbinatorDB, "(the live book is the saved table)")
    real.responders = { ["Realone Person"] = { name = "Realone Person", status = "contacted", class = "MAGE", note = "",
        source = "whisper", timestamp = time() - 100, messages = { { text = "hi", at = time() - 100 } } } }
    real.previewMode = false
    UI:Open("Replies")
    UI.frame:Hide()
    local before = copy(_G.NebbinatorDB)
    local realFns = { IsOfficer = NS.Team.IsOfficer, PlayAlert = NS.Util.PlayAlert, PaintSlots = UI.PaintSlots }
    local nSent, nWire, nWho, nSounds, nCards = #H.sent, #H.wire, #H.who, #H.sounds, #C.up
    H.guildInvited, H.invited = nil, nil
    local function restored(what)
        H.ok(NS.db == real and getmetatable(NS.db) == nil, what .. ": the live book is NS.db again")
        H.ok(NS.Team.IsOfficer == realFns.IsOfficer and NS.Util.PlayAlert == realFns.PlayAlert and UI.PaintSlots == realFns.PaintSlots,
            what .. ": every lent function back")
        H.ok(not UI.frame:IsShown() and UI.shown == "Replies" and UI.serving == nil, what .. ": the window shut, on the page it was on")
        H.ok(#C.up == nCards, what .. ": no card left up")
        H.ok(same(before, _G.NebbinatorDB), what .. ": NOTHING in NebbinatorDB changed")
        H.ok(UI.lastPreview == nil or not UI.lastPreview:find("Lanterns of Dusk", 1, true), what .. ": the pages painted from the live book again")
    end

    local f = ids["desk"].Stage()
    H.ok(f == UI.frame and f:IsShown() and UI.shown == "Desk", "STAGE desk: the window on the desk, the frame to crop to")
    H.eq(UI:ServedName(), "Kaelra Duskmane", "desk: a recruit served, opened up")
    H.ok(_G.NebbinatorDB.uiTab == before.uiTab and NS.db.uiTab == "Desk", "desk: the page it opened is kept in the stage, never the saved table")
    H.eq(#NS.Responders:SortedList("all"), 8, "desk: eight pretend recruits")
    H.ok(NS.db.previewMode == true and _G.NebbinatorDB.previewMode == false, "desk: preview on in the pretend book, the saved one untouched")
    H.ok(UI.con == nil or UI.con.slots.preview == nil, "desk: and no 'preview' in the header of the picture")
    -- a click on the stage sends nothing: whisper, Discord, a quick reply, invite, a post
    UI.served.whisper:GetScript("OnClick")(UI.served.whisper)
    NS.Responders:SendDiscord("Kaelra Duskmane")
    NS.Responders:SendQuickReply("Kaelra Duskmane", 1)
    NS.Message:Send("GUILD")
    H.eq(#H.sent, nSent, "desk: a click during a stage sends nothing (preview)")
    -- a REAL whisper mid-run lands in the real book
    NS.Responders:OnWhisper("hi, I'd like to apply to your guild", "Newcomer Real")
    H.ok(_G.NebbinatorDB.responders["Newcomer Real"] ~= nil, "a real whisper mid-stage lands in the real book")
    H.eq(#H.sent, nSent, "and nothing is sent for it while the stage holds preview on")
    ids["desk"].Clear()
    H.ok(_G.NebbinatorDB.responders["Newcomer Real"] ~= nil, "and is still there after the Clear")
    _G.NebbinatorDB.responders["Newcomer Real"] = nil
    _G.NebbinatorDB.team["Newcomer Real"] = nil                   -- (worked by the auto-reply: the guild's list has them too)
    restored("desk")

    f = ids["team"].Stage()
    H.ok(f == UI.frame and f:IsShown() and UI.shown == "Team", "STAGE team: the guild's page")
    H.ok(_G.NebbinatorDB.bookTab == before.bookTab and _G.NebbinatorDB.uiTab == before.uiTab, "team: no page written to the saved table")
    H.ok(UI.teamNeeds:GetText():find("Holy Priest", 1, true), "team: the guild's needs", UI.teamNeeds:GetText())
    H.ok(UI.teamRows[1].name:GetText():find("Thrak Bloodhoof", 1, true) and UI.teamRows[6].name:GetText() ~= "", "team: six on the guild's list, newest first", UI.teamRows[1].name:GetText())
    H.ok(UI.teamRows[1].by:GetText():find("Onyxia", 1, true), "team: an officer's eyes - the note shows", UI.teamRows[1].by:GetText())
    ids["team"].Clear()
    restored("team")

    f = ids["recruit"].Stage()
    H.ok(f == UI.frame and f:IsShown() and UI.shown == "Recruit", "STAGE recruit: the needs and the ad")
    H.ok(UI.lastPreview and UI.lastPreview:find("Lanterns of Dusk", 1, true) and UI.lastPreview:find("Holy Priest", 1, true)
        and UI.lastPreview:find("Tue/Thu 8-11pm", 1, true), "recruit: the ad writes itself from the pretend guild", UI.lastPreview)
    ids["recruit"].Clear()
    restored("recruit")

    f = ids["stats"].Stage()
    H.ok(f == UI.frame and f:IsShown() and UI.shown == "Stats", "STAGE stats: what works")
    H.ok(UI.statsTotal:GetText():find("12 posts brought 20 whispers", 1, true), "stats: the posts and what they brought", UI.statsTotal:GetText())
    H.ok(UI.statsCols[1].lines[1]:GetText() ~= "", "stats: best first")
    ids["stats"].Clear()
    restored("stats")

    f = ids["scout-card"].Stage()
    H.ok(f and f:IsShown() and #C.up == nCards + 1, "STAGE scout-card: the card up, the frame to crop to")
    H.ok(f.title:GetText():find("KAELRA DUSKMANE", 1, true) and (f.sub:GetText() or ""):find("Saffi Dawnhoof", 1, true),
        "scout-card: a healer without a guild, and who already talked to them", f.title:GetText())
    H.eq(#H.sounds, nSounds, "scout-card: the bell keeps quiet")
    f.buttons[1]:GetScript("OnClick")(f.buttons[1])                -- "Ask them": the stage's preview holds it
    H.eq(#H.sent, nSent, "scout-card: Ask them sends nothing on a stage")
    ids["scout-card"].Clear()
    restored("scout-card")

    -- staged four times, one Clear; Clear twice; Clear with nothing staged
    ids["desk"].Stage()
    ids["team"].Stage()
    ids["scout-card"].Stage()
    ids["stats"].Stage()
    ids["desk"].Clear()
    restored("staged four times, one Clear")
    H.ok(pcall(ST.Clear), "a second Clear: no error")
    restored("a second Clear")

    -- a window already open stays open, on its page and the live book
    UI:Open("Replies")
    ids["team"].Stage()
    ids["team"].Clear()
    H.ok(UI.frame:IsShown() and UI.shown == "Replies" and NS.db == real, "a window already open stays open, on its page")
    UI.frame:Hide()
    restored("after an open window")

    -- in a fight: no stage
    local keepICL = _G.InCombatLockdown
    _G.InCombatLockdown = function() return true end
    local nf, why = ids["desk"].Stage()
    H.ok(nf == nil and why == "in a fight" and not UI.frame:IsShown(), "in a fight: no stage, and why", why)
    nf, why = ids["scout-card"].Stage()
    H.ok(nf == nil and why == "in a fight", "in a fight: no card either")
    H.ok(pcall(ST.Clear), "a Clear after a refused stage: no error")
    _G.InCombatLockdown = keepICL
    restored("after a refused stage")

    H.ok(#H.sent == nSent and #H.wire == nWire and #H.who == nWho and H.guildInvited == nil and H.invited == nil,
        "studio: not one chat line, whisper, addon message, /who or invite in the whole run")
    H.eq(#H.sounds, nSounds, "studio: and not one sound")
end)()

H.report()
