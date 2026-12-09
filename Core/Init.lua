-- Nebbinator - Core/Init.lua
-- Namespace, saved variables, migration, slash commands, boot.

local ADDON, NS = ...
local T = NS.T
_G.Nebbinator = NS

NS.ADDON_NAME    = ADDON
-- One version, in the TOC. Keeping the number in two places is how the header
-- spent v3 announcing itself as 2.0.1.
NS.VERSION       = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version"))
                   or (GetAddOnMetadata and GetAddOnMetadata(ADDON, "Version")) or "dev"
-- _bisdev/deploy.sh writes "## X-BiS-Build: <branch>@<commit> <MMDD-HHMM>" into the COPY it puts in the game; a
-- released zip has none, so this is nil there. The window shows it faintly beside the version (UI.VersionMark).
NS.BUILD         = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "X-BiS-Build"))
                   or (GetAddOnMetadata and GetAddOnMetadata(ADDON, "X-BiS-Build")) or nil
NS.DB_VERSION    = 5               -- 5: Forever 1.0 (7 Nov 2026), a new install starts quiet (LoadDB)
NS.CHAT_LIMIT    = 255

--------------------------------------------------------------------
-- Defaults
--------------------------------------------------------------------

local function BuildNeedsDefaults()
    local t = {}
    for _, class in ipairs(NS.CLASSES) do
        t[class.key] = {}
        for _, spec in ipairs(class.specs) do
            t[class.key][spec.key] = 0
        end
    end
    return t
end

local function BuildTimesDefaults()
    local t = {}
    for _, day in ipairs(NS.DAYS) do t[day.key] = "" end
    return t
end

NS.DEFAULT_TEMPLATES = {
    {
        name = "Standard",
        text = "<{guild}> is recruiting {needs} for {content}. Raids {times}. Whisper me or join our Discord: {discord}",
    },
    {
        name = "Short",
        text = "<{guild}> recruiting: {needs}. {times}. Whisper for info!",
    },
    {
        name = "Roles only",
        text = "<{guild}> is looking for {tanks} tanks, {healers} healers and {dps} dps for {content}. Raids {times}. Discord: {discord}",
    },
}

NS.DEFAULT_KEYWORDS = "recruit,recruiting,guild,raid,raiding,invite,inv,join,spot,discord,info,interested,apply,application"

local function Defaults()
    return {
        dbVersion   = NS.DB_VERSION,
        needs       = BuildNeedsDefaults(),
        raidTimes   = BuildTimesDefaults(),
        templates   = NS.Util.CopyTable(NS.DEFAULT_TEMPLATES),
        activeTemplate = 1,

        guildName   = "",          -- blank = use the guild you are actually in
        discord     = "",
        content     = "raids",
        preText     = "",
        postText    = "",

        customEnabled = false,     -- ignore the template, send customText verbatim
        customText    = "",

        previewMode  = false,      -- print instead of send, for testing
        sendCooldown = 10,         -- seconds between manual broadcasts
        customChannels = "",       -- extra channel names, comma separated

        autoReply = {
            enabled     = false,
            mode        = "keywords",   -- "keywords" | "any"
            keywords    = NS.DEFAULT_KEYWORDS,
            text        = "Thanks for the interest in <{guild}>! We raid {times}. Everything you need is in our Discord: {discord}",
            cooldown    = 900,          -- per player, seconds
            maxPerMinute = 6,           -- hard spam brake
            skipGuildies = true,
            playSound   = false,        -- Forever 1.0: a new install rings nothing (it was true: every whisper)
            sound       = "bell",       -- deliberately not the ready-check sound
            soundOnlyNew = false,       -- false = ding on every message, not just first contact
            -- 21 Oct 2026, the review:
            classAware  = true,         -- "We need 2 Resto Shaman right now." when theirs is a class we need
            busy        = false,        -- launch-day mode: everyone gets busyText, keywords or not
            busyText    = "We're swamped with whispers right now! Everything is in our Discord: {discord} - an officer will whisper you back.",
        },

        -- Four canned whispers, one button each on every responder row.
        quickReplies = {
            { label = "Raid times", text = "Raid times work?" },
            { label = "Enchants",   text = "We expect raiders to consume and enchant their gear. Greens n Blues shouldnt be a thing this late in phase" },
            { label = "Loot",       text = "We use LC for loot and raiders need RCLC to get loot. We use a mix of Officers and Raiders" },
            { label = "Signups",    text = "Sign ups are a must. If you cant make it no worries but ALWAYS sign up" },
        },

        -- {name} is the responder; {realm} and {region} come from the client (21 Oct 2026: it said us and
        -- dreamscythe for everybody). Warcraft Logs' Forever address is UNVERIFIED - it is a setting.
        -- Since 21 Nov 2026 the client never says the realm (""): with {realm} in it the address is not built and
        -- the Logs button greys out, saying to write the realm into the address by hand (Responders R.NO_REALM).
        logsUrl = "https://fresh.warcraftlogs.com/character/{region}/{realm}/{name}",

        leadFinder = false,        -- watch channels for "LF guild" posts
        responders = {},
        minimap    = { hide = false, angle = 205 },
        window     = {},
        uiTab      = "Desk",       -- the page the window opens on (the desk is a page since 21 Oct 2026)
        filter     = "all",
        hiddenChannels = {},       -- send buttons right-clicked off the desk
        -- 21 Oct 2026, the review:
        scout      = false,        -- the party scout's cards (Core/Scout.lua); Forever 1.0: off for a new install
        scoutSeen  = {},           -- name -> when a card last asked about them
        remind     = 0,            -- minutes after a post to remind you, in a city (0 = never); Forever 1.0: 0, was 15
        stats      = { posts = {}, whispers = {} },   -- what works (Core/Stats.lua)
        officerRank = 1,           -- guild ranks 0..this are officers (BiS Guild's rule, the same number)
        team       = {},           -- the guild's list of prospects (Core/Team.lua)
        guilds     = {},           -- every other guild's book, parked (Core/Fence.lua)
    }
end

NS.Defaults = Defaults          -- Core/Fence.lua fills a new guild's book from these

--- FOREVER 1.0 (Arn, 7 Nov 2026): "every new user ... every module turned off" but "everybody that already has the
--- addons installed, I don't wanna change default settings that they have on". The three extras above went quiet
--- in Defaults(); a save from before (dbVersion < 5) that never wrote one of them read it as 4.x's default - so
--- that value is written into it, ONCE, before the new defaults fill anything in. Its own choices are untouched.
NS.FROZEN_V4 = { scout = true, remind = 15, autoReply = { playSound = true } }

local function FreezeV4(saved)
    for k, v in pairs(NS.FROZEN_V4) do
        if type(v) == "table" then
            if type(saved[k]) ~= "table" then saved[k] = {} end
            for k2, v2 in pairs(v) do
                if saved[k][k2] == nil then saved[k][k2] = v2 end
            end
        elseif saved[k] == nil then
            saved[k] = v
        end
    end
end

--------------------------------------------------------------------
-- Boot
--------------------------------------------------------------------

function NS:LoadDB()
    -- FOREVER ONLY (Arn, 21 Oct 2026: "this is a forever addon no more tbc support"). Forever keeps its
    -- own WTF folder, so nothing from the TBC 1.x/2.x days (NubbinatorDB) can be on this client: the old
    -- migration went. A beta save from 3.x fills in whatever is new.
    -- A NEW INSTALL is decided HERE, on the table as the game handed it, before anything is merged into it:
    -- none (or empty) = new = the quiet Defaults(), stamped 5 so the freeze below never runs on it.
    local saved = _G.NebbinatorDB
    if type(saved) ~= "table" or next(saved) == nil then
        saved = Defaults()
    else
        if (tonumber(saved.dbVersion) or 0) < 5 then FreezeV4(saved) end   -- once: the stamp below is 5
        saved = NS.Util.ApplyDefaults(saved, Defaults())
        saved.windows = nil
        -- the old fixed logs address becomes the one that reads your realm and region
        if saved.logsUrl == "https://fresh.warcraftlogs.com/character/us/dreamscythe/{name}" then
            saved.logsUrl = Defaults().logsUrl
        end
    end

    -- the desk became the window's first page (21 Oct 2026): a 3.x save opens on it, not on Recruit
    if (tonumber(saved.dbVersion) or 0) < 4 then saved.uiTab, saved.bookOpen = "Desk", nil end
    saved.dbVersion = NS.DB_VERSION
    _G.NebbinatorDB = saved
    self.db = saved

    -- Normalise responder records written by older builds.
    for name, data in pairs(self.db.responders) do
        if type(data) ~= "table" then
            self.db.responders[name] = nil
        else
            data.name      = data.name or name
            data.status    = data.status or "new"
            data.messages  = data.messages or { { text = data.message or "", at = data.timestamp or time() } }
            data.timestamp = data.timestamp or time()
            data.note      = data.note or ""
            data.message   = nil
        end
    end
end

--------------------------------------------------------------------
-- The toggles. A slash command and a checkbox must never be two
-- different ways of writing the same key, so both land here.
--------------------------------------------------------------------

function NS.TogglePreview()
    NS.db.previewMode = not NS.db.previewMode
    NS.Say("preview " .. (NS.db.previewMode and "on - nothing sends" or "off - live"),
        NS.db.previewMode and "warn" or "good")
    NS.UI:Refresh()
end

function NS.ToggleAutoReply()
    NS.db.autoReply.enabled = not NS.db.autoReply.enabled
    NS.Say("auto-reply " .. (NS.db.autoReply.enabled and "on" or "off"),
        NS.db.autoReply.enabled and "good" or "warn")
    NS.UI:Refresh()
end

--- Everything below is owned by exactly one function, and both the options
--- window and the slash command call it. Two paths that write the same key
--- separately drift; two paths through one function cannot.
function NS.SetCooldown(seconds)
    seconds = tonumber(seconds) or 10
    if seconds < 5 then seconds = 5 elseif seconds > 120 then seconds = 120 end
    NS.db.sendCooldown = seconds
    NS.UI:Refresh()
end

function NS.ToggleSound()
    NS.db.autoReply.playSound = not NS.db.autoReply.playSound
    NS.Say("alert sound " .. (NS.db.autoReply.playSound and "on" or "off"),
        NS.db.autoReply.playSound and "good" or "warn")
    NS.UI:Refresh()
end

function NS.ToggleSoundOnlyNew()
    NS.db.autoReply.soundOnlyNew = not NS.db.autoReply.soundOnlyNew
    NS.UI:Refresh()
end

function NS.ToggleLeadFinder()
    NS.db.leadFinder = not NS.db.leadFinder
    NS.Say("lead finder " .. (NS.db.leadFinder and "on" or "off"),
        NS.db.leadFinder and "good" or "warn")
    NS.UI:Refresh()
end

--- Pick a sound by its position in NS.SOUNDS, and play it so you hear what you
--- picked. The options stepper walks the list with this.
function NS.SetSoundIndex(index)
    index = tonumber(index) or 2
    if index < 1 then index = 1 elseif index > #NS.SOUNDS then index = #NS.SOUNDS end
    local sound = NS.SOUNDS[index]
    NS.db.autoReply.sound = sound.key
    NS.Util.PlayAlert(sound.key)
    NS.UI:Refresh()
end

function NS.SetChannels(text)
    NS.db.customChannels = NS.Util.Trim(text or "")
    NS.UI:Refresh()
end

function NS.SetDiscord(link)
    NS.db.discord = NS.Util.Trim(link)
    NS.UI:Refresh()
end

function NS.ToggleClassAware()
    NS.db.autoReply.classAware = not NS.db.autoReply.classAware
    NS.UI:Refresh()
end

function NS.ToggleBusy()
    NS.db.autoReply.busy = not NS.db.autoReply.busy
    NS.Say("launch-day mode " .. (NS.db.autoReply.busy and "on - everyone gets the busy reply" or "off"),
        NS.db.autoReply.busy and "gold" or "ink2")
    NS.UI:Refresh()
end

function NS.SetRemind(mins)
    NS.db.remind = math.max(0, math.min(60, tonumber(mins) or 0))
    NS.UI:Refresh()
end

function NS.SetOfficerRank(n)
    NS.db.officerRank = math.max(0, math.min(9, tonumber(n) or 1))
    NS.Responders.rosterDirty = true
    NS.UI:Refresh()
end

function NS.ToggleScout()
    NS.db.scout = not NS.db.scout
    NS.Say("party scout " .. (NS.db.scout and "on" or "off"), NS.db.scout and "good" or "warn")
    NS.UI:Refresh()
end

function NS.ToggleMinimap()
    NS.db.minimap.hide = not NS.db.minimap.hide
    NS.Minimap:Update()
    NS.Say("minimap button " .. (NS.db.minimap.hide and "hidden" or "shown"),
        NS.db.minimap.hide and "warn" or "good")
    NS.UI:Refresh()
end

function NS.ResetWindow()
    NS.db.window = {}
    if NS.UI.frame then
        NS.UI.frame:ClearAllPoints()
        NS.UI.frame:SetPoint("CENTER")
    end
    if NS.UI.opt then NS.UI.opt:Recenter() end
    NS.Say("window put back", "ink2")
end

--------------------------------------------------------------------
-- The shared BiS channel (Libs/LibBiSComm-1.0, embedded from _bisdev).
--
-- It is NOT a Nebbinator feature and no setting here may gate it: just having
-- this addon installed makes the client answer WHERE and SUM for any BiS
-- summoner in the raid, which is the whole point of "one addon gets you half
-- way". Only /bis off mutes it. The lib has no SavedVariables of its own, so
-- that off switch is remembered here and restored next login.
--------------------------------------------------------------------

NS.Comm = {}

function NS.Comm.Lib() return _G.LibBiSComm end

function NS.Comm.Boot()
    local lib = _G.LibBiSComm
    if not lib then return end
    lib:RegisterAddon(ADDON, NS.VERSION)
    if NS.db and NS.db.comm == false then lib:SetEnabled(false) end
    if NS.db and NS.db.commShare == false and lib.SetSharing then lib:SetSharing(false) end   -- /biscomm share off (minor 12)
    lib:Boot()
    if NS.db and lib.LootStore then  -- minor 21: the raid loot recorder's book (the lib fences it per guild itself)
        NS.db.lootBook = NS.db.lootBook or {}
        lib:LootStore(NS.db.lootBook)
    end
end

function NS.Comm.Save()
    local lib = _G.LibBiSComm
    if lib and NS.db then NS.db.comm = lib:Enabled() and true or false end
    if lib and NS.db and lib.Sharing then NS.db.commShare = lib:Sharing() end
end

function NS:Initialize()
    self:LoadDB()
    NS.Fence.Settle()                       -- this guild's book live, nobody else's (Core/Fence.lua)

    NS.Message:Initialize()
    NS.Responders:Initialize()
    NS.Comm.Boot()
    if NS.Team then NS.Team.Boot() end      -- the guild's desk and needs (Core/Team.lua)
    NS.UI:Initialize()
    NS.UI:RegisterSettingsPage()            -- BiS> Nebbinator in the game's options (UI/Options.lua)
    NS.Minimap:Initialize()                 -- after it: the right click opens that page

    NS.Say("ready", "good")
end

--------------------------------------------------------------------
-- Slash commands
--------------------------------------------------------------------

-- SHORT WORDS (Arn, 6 Nov 2026: "any thing more than 3 or 4 letters cut it down"): every subcommand longer than
-- 4 letters answers to a word of 4 or fewer too. The long words keep working - a macro or a habit never breaks.
-- Every word on the left is turned into the one on the right before the command is picked.
NS.SLASH_WORDS = {
    show = "", r = "desk", responders = "desk",
    opt = "config", options = "config", settings = "config",
    test = "preview", rep = "reply", chan = "channels", disc = "discord",
    sct = "scout", mini = "minimap", rst = "reset",
}

--- The command a typed word means ("rep" -> "reply", "Options" -> "config").
function NS.SlashWord(w)
    w = tostring(w or ""):lower()
    return NS.SLASH_WORDS[w] or w
end

local function HandleSlash(msg)
    local cmd, rest = msg:match("^(%S*)%s*(.-)$")
    cmd = NS.SlashWord(cmd)

    if cmd == "" then
        NS.UI:Toggle()
    elseif cmd == "desk" then
        NS.UI:Toggle("Desk")
    elseif cmd == "config" then
        NS.UI:ToggleOptions()
    elseif cmd == "book" then
        NS.UI:Open()
        NS.UI:ToggleBook()
    elseif cmd == "preview" then
        NS.TogglePreview()
        NS.Util.Print("Preview mode " .. (NS.db.previewMode
            and NS.T.text("warn", "ON") .. " - nothing is really sent"
            or NS.T.text("good", "OFF") .. " - messages go live"))
    elseif cmd == "reply" then
        NS.ToggleAutoReply()
        NS.Util.Print("Auto-reply " .. (NS.db.autoReply.enabled
            and NS.T.text("good", "ON") or NS.T.text("warn", "OFF")))
    elseif cmd == "channels" then
        if rest ~= "" then
            NS.SetChannels(rest)
            NS.Util.Print("Extra channels: " .. NS.db.customChannels)
        else
            NS.Util.Print("Extra channels: " .. (NS.db.customChannels ~= "" and NS.db.customChannels
                or NS.T.text("warn", "none")))
        end
    elseif cmd == "discord" then
        if rest ~= "" then
            NS.SetDiscord(rest)
            NS.Util.Print("Discord link set to " .. NS.db.discord)
        else
            NS.Util.Print("Discord link: " .. (NS.db.discord ~= "" and NS.db.discord
                or NS.T.text("warn", "not set")))
        end
    elseif cmd == "scout" then
        NS.ToggleScout()
        NS.Util.Print("Party scout " .. (NS.db.scout and NS.T.text("good", "ON") or NS.T.text("warn", "OFF")))
    elseif cmd == "minimap" then
        NS.ToggleMinimap()
        NS.Util.Print("Minimap button " .. (NS.db.minimap.hide and "hidden" or "shown"))
    elseif cmd == "reset" then
        NS.ResetWindow()
        NS.Util.Print("window put back in the middle.")
    else
        -- each long word with its short one beside it, in brackets
        local function line(cmd, short, what)
            print("  " .. NS.T.text("accent", "/bisn" .. (cmd ~= "" and (" " .. cmd) or ""))
                .. (short and NS.T.text("muted", " (" .. short .. ")") or "") .. " - " .. what)
        end
        NS.Util.Print("commands:")
        line("", nil, "open the window")
        line("desk", nil, "open it on the desk")
        line("book", nil, "step between the desk and the last other page")
        line("config", "opt", "open the options window")
        line("preview", "test", "toggle preview mode")
        line("reply", "rep", "toggle auto-reply")
        line("scout", "sct", "toggle the party scout's cards")
        line("discord <link>", "disc", "set the Discord invite")
        line("channels <a, b>", "chan", "extra channels to post to")
        line("minimap", "mini", "show or hide the minimap button")
        line("reset", "rst", "put the window back")
    end
end

-- /bisn is the command (Arn, 12 Oct 2026): the family's /bis* commands -- /bish,
-- /bist, /bisg. The old ones are kept as aliases so nobody's fingers break.
SLASH_NEBBINATOR1 = "/bisn"
SLASH_NEBBINATOR2 = "/nb"
SLASH_NEBBINATOR3 = "/ns"
SLASH_NEBBINATOR4 = "/nebbinator"
SlashCmdList["NEBBINATOR"] = HandleSlash

--------------------------------------------------------------------
-- Events
--------------------------------------------------------------------

local boot = CreateFrame("Frame")
boot:RegisterEvent("ADDON_LOADED")
boot:RegisterEvent("PLAYER_LOGIN")
boot:RegisterEvent("PLAYER_LOGOUT")
boot:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON then
        NS.loadedVars = true
    elseif event == "PLAYER_LOGIN" then
        NS:Initialize()
    elseif event == "PLAYER_LOGOUT" then
        -- the lib has no SavedVariables; its off switch is ours to remember
        NS.Comm.Save()
    end
end)
