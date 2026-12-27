-- pro_ins_gat.lua
-- Surveys every musical instrument across all civilizations in the loaded world.
-- Instruments in DF are procedurally generated per-civilization at worldgen,
-- stored in df.global.world.raws.itemdefs.instruments.
--
-- Emits one sortable table per civilization that has instruments, grouped by
-- race and color-coded: dwarf red, elf yellow, human blue, goblin green,
-- kobold magenta. Only the five player races are shown.
-- Type is read from inst.music_skill (job_skill enum integer, resolved via
-- df.job_skill[skill]). Civilization is read from inst.source_enid, with
-- musical_forms as fallback.
--
-- Usage: same as the other scripts in this set (run via DFHack console).

local function safe(f, ...)
    local ok, r = pcall(f, ...)
    if ok then return r end
end

local function is_valid_utf8(s)
    if type(s) ~= 'string' then return false end
    if utf8 and utf8.len then
        local ok, len = pcall(utf8.len, s)
        if ok and len ~= nil then return true end
    end
    local i, n = 1, #s
    while i <= n do
        local b = s:byte(i)
        if b < 0x80 then
            i = i + 1
        elseif b >= 0xC2 and b <= 0xDF then
            local b2 = s:byte(i + 1)
            if not b2 or b2 < 0x80 or b2 > 0xBF then return false end
            i = i + 2
        elseif b >= 0xE0 and b <= 0xEF then
            local b2, b3 = s:byte(i + 1), s:byte(i + 2)
            if not b2 or not b3 or b2 < 0x80 or b2 > 0xBF or b3 < 0x80 or b3 > 0xBF then return false end
            i = i + 3
        elseif b >= 0xF0 and b <= 0xF4 then
            local b2, b3, b4 = s:byte(i + 1), s:byte(i + 2), s:byte(i + 3)
            if not b2 or not b3 or not b4
                or b2 < 0x80 or b2 > 0xBF
                or b3 < 0x80 or b3 > 0xBF
                or b4 < 0x80 or b4 > 0xBF then return false end
            i = i + 4
        else
            return false
        end
    end
    return true
end

-- DF raw strings are CP437; convert only when not already valid UTF-8.
local function to_utf8(s)
    s = tostring(s)
    if is_valid_utf8(s) then return s end
    local conv = safe(dfhack.df2utf, s)
    return conv or s
end

-- Fold Latin-1 / Latin-Extended letters to ASCII base, then uppercase.
-- "Ôtthat" -> "OTTHAT", "Fûbeg" -> "FUBEG", "emär" -> "EMAR".
local FOLD = {
    ['À']='A',['Á']='A',['Â']='A',['Ã']='A',['Ä']='A',['Å']='A',['Æ']='AE',
    ['Ç']='C',['È']='E',['É']='E',['Ê']='E',['Ë']='E',
    ['Ì']='I',['Í']='I',['Î']='I',['Ï']='I',
    ['Ð']='D',['Ñ']='N',
    ['Ò']='O',['Ó']='O',['Ô']='O',['Õ']='O',['Ö']='O',['Ø']='O',
    ['Ù']='U',['Ú']='U',['Û']='U',['Ü']='U',['Ý']='Y',['Þ']='TH',['ß']='SS',
    ['à']='a',['á']='a',['â']='a',['ã']='a',['ä']='a',['å']='a',['æ']='ae',
    ['ç']='c',['è']='e',['é']='e',['ê']='e',['ë']='e',
    ['ì']='i',['í']='i',['î']='i',['ï']='i',
    ['ð']='d',['ñ']='n',
    ['ò']='o',['ó']='o',['ô']='o',['õ']='o',['ö']='o',['ø']='o',
    ['ù']='u',['ú']='u',['û']='u',['ü']='u',['ý']='y',['þ']='th',['ÿ']='y',
}

local function fold_ascii(s)
    s = to_utf8(s)
    local out = {}
    for _, cp in utf8.codes(s) do
        local ch = utf8.char(cp)
        out[#out+1] = FOLD[ch] or ch
    end
    return table.concat(out)
end

-- Key used for LANGUAGE_DICT lookups.
local function norm_key(s)
    return fold_ascii(s):upper()
end

local function html(s)
    s = to_utf8(s)
    return (s:gsub('&', '&amp;'):gsub('<', '&lt;'):gsub('>', '&gt;'))
end


local function fold_ascii(s)
    s = to_utf8(s)
    -- map each codepoint; keep ASCII as-is
    local out = {}
    for _, cp in utf8.codes(s) do
        local ch = utf8.char(cp)
        out[#out+1] = FOLD[ch] or ch
    end
    return table.concat(out)
end

local function html(s)
    s = to_utf8(s)
    return (s:gsub('&', '&amp;'):gsub('<', '&lt;'):gsub('>', '&gt;'))
end

if not dfhack.isWorldLoaded() then
    qerror('No world data loaded yet. Try again after loading the save.')
end

-- Race -> color for civilization headings and index links.
local RACE_COLORS = {
    DWARF  = '#ff5555', -- red
    ELF    = '#ffff55', -- yellow
    HUMAN  = '#5599ff', -- blue
    GOBLIN = '#55cc55', -- green
    KOBOLD = '#ff55ff', -- magenta
}
-- Display names for race ids.
local RACE_NAMES = {
    DWARF  = 'Dwarves',
    ELF    = 'Elves',
    HUMAN  = 'Humans',
    GOBLIN = 'Goblins',
    KOBOLD = 'Kobolds',
}
local RACE_ORDER = { 'DWARF', 'ELF', 'HUMAN', 'GOBLIN', 'KOBOLD' }

-- Material -> hex color for instrument pieces/bodies.
local MATERIAL_COLORS = {
    Wood    = '#9c6633', -- brown
    Cloth   = '#b8a600', -- dark yellow
    Leather = '#cc6600', -- dark orange
    Stone   = '#c8c8c8', -- light gray
    Metal   = '#6e6e6e', -- dark gray
    Glass   = '#33cc55', -- green
    Ceramic = '#33dddd', -- cyan
    Bone    = '#ffff99', -- light yellow
    Shell   = '#ffc3a1', -- light yellow
}

-- =========================================================================
local LANGUAGE_DICT = {
  ["ABBEY"] = {
    ELF = "cebela",
    GOBLIN = "xenmu",
    HUMAN = "nithros",
    DWARF = "kulet"
  },
  ["ACE"] = {
    ELF = "adi",
    GOBLIN = "ogo",
    HUMAN = "ilpi",
    DWARF = "alak"
  },
  ["ACT"] = {
    ELF = "arÃ³",
    GOBLIN = "lÃ¢sm",
    HUMAN = "use",
    DWARF = "bidok"
  },
  ["AFTER"] = {
    ELF = "ifife",
    GOBLIN = "lÃ»bu",
    HUMAN = "agtha",
    DWARF = "nicol"
  },
  ["AGE"] = {
    ELF = "eyo",
    GOBLIN = "abo",
    HUMAN = "thad",
    DWARF = "anam"
  },
  ["AGELESS"] = {
    ELF = "datha",
    GOBLIN = "usnusp",
    HUMAN = "rom",
    DWARF = "gatal"
  },
  ["ALE"] = {
    ELF = "warerÃ¨",
    GOBLIN = "ngub",
    HUMAN = "kasmko",
    DWARF = "mabdug"
  },
  ["ANCIENT"] = {
    ELF = "fathinu",
    GOBLIN = "ekxox",
    HUMAN = "woge",
    DWARF = "zustash"
  },
  ["ANGEL"] = {
    ELF = "thili",
    GOBLIN = "asmuk",
    HUMAN = "idla",
    DWARF = "sedil"
  },
  ["ANGER"] = {
    ELF = "fomire",
    GOBLIN = "ok",
    HUMAN = "othag",
    DWARF = "ustos"
  },
  ["ANIMAL"] = {
    ELF = "fela",
    GOBLIN = "slulasp",
    HUMAN = "dik",
    DWARF = "emÃ¤r"
  },
  ["APE"] = {
    ELF = "aweme",
    GOBLIN = "ozse",
    HUMAN = "tunem",
    DWARF = "izeg"
  },
  ["APPLE"] = {
    ELF = "fena",
    GOBLIN = "slusna",
    HUMAN = "ramet",
    DWARF = "bemÃ²ng"
  },
  ["ARCH"] = {
    ELF = "Ã¿aniye",
    GOBLIN = "sasne",
    HUMAN = "icmon",
    DWARF = "gost"
  },
  ["ARM"] = {
    ELF = "atho",
    GOBLIN = "odu",
    HUMAN = "ozi",
    DWARF = "Ã¶ntak"
  },
  ["ARMOR"] = {
    ELF = "datome",
    GOBLIN = "nuklat",
    HUMAN = "stalcon",
    DWARF = "tosid"
  },
  ["ARROW"] = {
    ELF = "lari",
    GOBLIN = "ost",
    HUMAN = "nek",
    DWARF = "feb"
  },
  ["ARTIFICE"] = {
    ELF = "aratha",
    GOBLIN = "urdu",
    HUMAN = "lÃ¡stta",
    DWARF = "berim"
  },
  ["ASH"] = {
    ELF = "imeri",
    GOBLIN = "usmdas",
    HUMAN = "cish",
    DWARF = "ibruk"
  },
  ["AUNT"] = {
    ELF = "thÃ¹na",
    GOBLIN = "uto",
    HUMAN = "ani",
    DWARF = "ermis"
  },
  ["AURA"] = {
    ELF = "arazi",
    GOBLIN = "nol",
    HUMAN = "shato",
    DWARF = "thoth"
  },
  ["AUTUMN"] = {
    ELF = "fidale",
    GOBLIN = "dab",
    HUMAN = "almef",
    DWARF = "thatthil"
  },
  ["AWE-INSPIRING"] = {
    ELF = "tarathe",
    GOBLIN = "nolsmu",
    HUMAN = "oÃ±od",
    DWARF = "gÃ²stang"
  },
  ["AXE"] = {
    ELF = "cuthefi",
    GOBLIN = "agun",
    HUMAN = "osp",
    DWARF = "libash"
  },
  ["BACK"] = {
    ELF = "cede",
    GOBLIN = "ung",
    HUMAN = "arin",
    DWARF = "lakish"
  },
  ["BAD"] = {
    ELF = "otoga",
    GOBLIN = "stotho",
    HUMAN = "umo",
    DWARF = "asdos"
  },
  ["BALD"] = {
    ELF = "dinade",
    GOBLIN = "bor",
    HUMAN = "rostfen",
    DWARF = "roder"
  },
  ["BAKE"] = {
    ELF = "cenopu",
    GOBLIN = "osm",
    HUMAN = "hiÃ±er",
    DWARF = "nel"
  },
  ["BALL"] = {
    ELF = "Ã¨le",
    GOBLIN = "enu",
    HUMAN = "ohe",
    DWARF = "biban"
  },
  ["BANE"] = {
    ELF = "timafi",
    GOBLIN = "stÃ¶l",
    HUMAN = "nazweng",
    DWARF = "ugog"
  },
  ["BAR"] = {
    ELF = "emu",
    GOBLIN = "zak",
    HUMAN = "tod",
    DWARF = "ish"
  },
  ["BARB"] = {
    ELF = "Ãºpe",
    GOBLIN = "tuxxu",
    HUMAN = "zomuth",
    DWARF = "robek"
  },
  ["BATH"] = {
    ELF = "amama",
    GOBLIN = "ugas",
    HUMAN = "bepa",
    DWARF = "olmul"
  },
  ["BATTLE"] = {
    ELF = "thafatha",
    GOBLIN = "ustrok",
    HUMAN = "noloc",
    DWARF = "nokzam"
  },
  ["BEAK"] = {
    ELF = "etini",
    GOBLIN = "gosma",
    HUMAN = "kes",
    DWARF = "emuth"
  },
  ["BEAST"] = {
    ELF = "Ã¬le",
    GOBLIN = "kÃ¥bu",
    HUMAN = "suku",
    DWARF = "fer"
  },
  ["BEAR"] = {
    ELF = "atha",
    GOBLIN = "ron",
    HUMAN = "rorec",
    DWARF = "uvel"
  },
  ["BEAR_VERB"] = {
    ELF = "alo",
    GOBLIN = "zudÃ¶l",
    HUMAN = "musda",
    DWARF = "dolush"
  },
  ["BEE"] = {
    ELF = "aveÃ¿a",
    GOBLIN = "zaxo",
    HUMAN = "uzu",
    DWARF = "agÃªk"
  },
  ["BEER"] = {
    ELF = "mafina",
    GOBLIN = "ospo",
    HUMAN = "onaf",
    DWARF = "ucat"
  },
  ["BEETLE"] = {
    ELF = "pama",
    GOBLIN = "strog",
    HUMAN = "agthreb",
    DWARF = "ngÃ¡rak"
  },
  ["BEGUILER"] = {
    ELF = "mathÃºva",
    GOBLIN = "osmze",
    HUMAN = "kaslal",
    DWARF = "enir"
  },
  ["BELCH"] = {
    ELF = "bulifo",
    GOBLIN = "ulu",
    HUMAN = "seggu",
    DWARF = "ugath"
  },
  ["BERRY"] = {
    ELF = "ada",
    GOBLIN = "smug",
    HUMAN = "tikbo",
    DWARF = "lisig"
  },
  ["BIG"] = {
    ELF = "mamo",
    GOBLIN = "tÃ¶bog",
    HUMAN = "apu",
    DWARF = "etÃ¤g"
  },
  ["BILE"] = {
    ELF = "icithi",
    GOBLIN = "stran",
    HUMAN = "sluste",
    DWARF = "erong"
  },
  ["BIN"] = {
    ELF = "masa",
    GOBLIN = "sputo",
    HUMAN = "itlud",
    DWARF = "osed"
  },
  ["BIRD"] = {
    ELF = "arÃ­le",
    GOBLIN = "umung",
    HUMAN = "eman",
    DWARF = "lanlar"
  },
  ["BLACK"] = {
    ELF = "opa",
    GOBLIN = "ogur",
    HUMAN = "oth",
    DWARF = "udir"
  },
  ["BLADE"] = {
    ELF = "eli",
    GOBLIN = "roz",
    HUMAN = "ushav",
    DWARF = "tarmid"
  },
  ["BLAZE"] = {
    ELF = "mifava",
    GOBLIN = "uxzo",
    HUMAN = "asri",
    DWARF = "sÃ¡krith"
  },
  ["BLIND"] = {
    ELF = "nanotha",
    GOBLIN = "ostad",
    HUMAN = "odu",
    DWARF = "nural"
  },
  ["BLISTER"] = {
    ELF = "licesi",
    GOBLIN = "zÃ»spo",
    HUMAN = "ijat",
    DWARF = "bugsud"
  },
  ["BLOAT"] = {
    ELF = "oma",
    GOBLIN = "moslÃ¶",
    HUMAN = "iquob",
    DWARF = "okag"
  },
  ["BLOOD"] = {
    ELF = "cameda",
    GOBLIN = "ogom",
    HUMAN = "cadem",
    DWARF = "nazush"
  },
  ["BLOODY"] = {
    ELF = "cida",
    GOBLIN = "dotom",
    HUMAN = "caquot",
    DWARF = "nashon"
  },
  ["BLOSSOM"] = {
    ELF = "lolama",
    GOBLIN = "zÃ¶slu",
    HUMAN = "shibbi",
    DWARF = "Ã¢trid"
  },
  ["BLUE"] = {
    ELF = "itho",
    GOBLIN = "oxsa",
    HUMAN = "aro",
    DWARF = "enÃ´r"
  },
  ["BOAR"] = {
    ELF = "lebeyu",
    GOBLIN = "oke",
    HUMAN = "stral",
    DWARF = "dÃ¹stik"
  },
  ["BOAT"] = {
    ELF = "efeye",
    GOBLIN = "usasp",
    HUMAN = "leto",
    DWARF = "kogan"
  },
  ["BODICE"] = {
    ELF = "lemathe",
    GOBLIN = "obxo",
    HUMAN = "renal",
    DWARF = "ingish"
  },
  ["BOG"] = {
    ELF = "abure",
    GOBLIN = "onu",
    HUMAN = "hoth",
    DWARF = "dudgoth"
  },
  ["BOIL"] = {
    ELF = "camaba",
    GOBLIN = "nguzo",
    HUMAN = "omsuth",
    DWARF = "stalkÃ²b"
  },
  ["BOIL_V"] = {
    ELF = "afatha",
    GOBLIN = "asttu",
    HUMAN = "birta",
    DWARF = "themor"
  },
  ["BOLD"] = {
    ELF = "iÃ¿e",
    GOBLIN = "oz",
    HUMAN = "ring",
    DWARF = "murak"
  },
  ["BOLT"] = {
    ELF = "ene",
    GOBLIN = "okom",
    HUMAN = "thora",
    DWARF = "alÃ¥th"
  },
  ["BONE"] = {
    ELF = "one",
    GOBLIN = "mudo",
    HUMAN = "sut",
    DWARF = "osod"
  },
  ["BOOK"] = {
    ELF = "soya",
    GOBLIN = "zosto",
    HUMAN = "thothil",
    DWARF = "thÃ®kut"
  },
  ["BOOT"] = {
    ELF = "emudi",
    GOBLIN = "stokko",
    HUMAN = "ari",
    DWARF = "cog"
  },
  ["BOTHER"] = {
    ELF = "bareca",
    GOBLIN = "asa",
    HUMAN = "umac",
    DWARF = "selsten"
  },
  ["BOW"] = {
    ELF = "ramÃ­",
    GOBLIN = "uneg",
    HUMAN = "ethro",
    DWARF = "egdoth"
  },
  ["BOW_VERB"] = {
    ELF = "thiwa",
    GOBLIN = "uku",
    HUMAN = "sodu",
    DWARF = "othsin"
  },
  ["BRAIN"] = {
    ELF = "ereni",
    GOBLIN = "ulux",
    HUMAN = "tura",
    DWARF = "idek"
  },
  ["BREACH"] = {
    ELF = "fecaci",
    GOBLIN = "stratÃ¢b",
    HUMAN = "ostsi",
    DWARF = "Ã¹st"
  },
  ["BREECHES"] = {
    ELF = "niriwa",
    GOBLIN = "olu",
    HUMAN = "ecroh",
    DWARF = "suthmam"
  },
  ["BREAD"] = {
    ELF = "medo",
    GOBLIN = "goso",
    HUMAN = "lam",
    DWARF = "Ã­m"
  },
  ["BREAK"] = {
    ELF = "rire",
    GOBLIN = "astrum",
    HUMAN = "tet",
    DWARF = "okab"
  },
  ["BREAKFAST"] = {
    ELF = "enele",
    GOBLIN = "sod",
    HUMAN = "zekdu",
    DWARF = "onlÃ¬l"
  },
  ["BREATH"] = {
    ELF = "larÃ¬na",
    GOBLIN = "kug",
    HUMAN = "togi",
    DWARF = "gasol"
  },
  ["BREED"] = {
    ELF = "erise",
    GOBLIN = "smusm",
    HUMAN = "loge",
    DWARF = "tegir"
  },
  ["BREW"] = {
    ELF = "uyira",
    GOBLIN = "um",
    HUMAN = "sumost",
    DWARF = "namÃ sh"
  },
  ["BRIDE"] = {
    ELF = "awiri",
    GOBLIN = "snonggom",
    HUMAN = "thina",
    DWARF = "noval"
  },
  ["BRIDLE"] = {
    ELF = "bimawa",
    GOBLIN = "olÃ´t",
    HUMAN = "quispep",
    DWARF = "shalig"
  },
  ["BRIGHT"] = {
    ELF = "cele",
    GOBLIN = "ur",
    HUMAN = "nepe",
    DWARF = "shin"
  },
  ["BRISTLE"] = {
    ELF = "femeli",
    GOBLIN = "gorno",
    HUMAN = "spishab",
    DWARF = "lek"
  },
  ["BRILLIANT"] = {
    ELF = "vÃ­Ã¿o",
    GOBLIN = "snuko",
    HUMAN = "daze",
    DWARF = "Ã¤kim"
  },
  ["BRIM"] = {
    ELF = "fita",
    GOBLIN = "nguxur",
    HUMAN = "laka",
    DWARF = "kÃ¢kdal"
  },
  ["BROIL"] = {
    ELF = "facicÃ©",
    GOBLIN = "kusmke",
    HUMAN = "mintut",
    DWARF = "stumÃ¤m"
  },
  ["BROTHER"] = {
    ELF = "oleme",
    GOBLIN = "osnu",
    HUMAN = "age",
    DWARF = "alud"
  },
  ["BRUNCH"] = {
    ELF = "fetili",
    GOBLIN = "uxa",
    HUMAN = "udda",
    DWARF = "olom"
  },
  ["BUCK"] = {
    ELF = "futace",
    GOBLIN = "slÃ´bo",
    HUMAN = "ilan",
    DWARF = "Ã«lot"
  },
  ["BUCKLE"] = {
    ELF = "lete",
    GOBLIN = "ast",
    HUMAN = "iddim",
    DWARF = "rozsed"
  },
  ["BUNCH"] = {
    ELF = "medÃ©",
    GOBLIN = "gosp",
    HUMAN = "dag",
    DWARF = "thos"
  },
  ["BURDEN"] = {
    ELF = "curo",
    GOBLIN = "stok",
    HUMAN = "molu",
    DWARF = "okon"
  },
  ["BURN"] = {
    ELF = "cilole",
    GOBLIN = "mugub",
    HUMAN = "istro",
    DWARF = "nÃ¯ng"
  },
  ["BURY"] = {
    ELF = "nula",
    GOBLIN = "uno",
    HUMAN = "donu",
    DWARF = "ostar"
  },
  ["BUSH"] = {
    ELF = "alithi",
    GOBLIN = "ngontek",
    HUMAN = "iwo",
    DWARF = "rorul"
  },
  ["BUSHEL"] = {
    ELF = "ifi",
    GOBLIN = "ugstol",
    HUMAN = "rimtil",
    DWARF = "kovath"
  },
  ["BUST_NOUN"] = {
    ELF = "sasifi",
    GOBLIN = "dusnu",
    HUMAN = "thrura",
    DWARF = "Ã¥blel"
  },
  ["BUST_VERB"] = {
    ELF = "thaba",
    GOBLIN = "star",
    HUMAN = "mosmik",
    DWARF = "stal"
  },
  ["BUSINESS"] = {
    ELF = "cuseni",
    GOBLIN = "dÃ¶dong",
    HUMAN = "rodi",
    DWARF = "girtol"
  },
  ["BUSY"] = {
    ELF = "yicethu",
    GOBLIN = "umub",
    HUMAN = "cado",
    DWARF = "kitÃ¯g"
  },
  ["BUTCHER"] = {
    ELF = "uwale",
    GOBLIN = "slust",
    HUMAN = "rashcat",
    DWARF = "lokast"
  },
  ["BUTTER"] = {
    ELF = "necitho",
    GOBLIN = "lel",
    HUMAN = "rozmo",
    DWARF = "reked"
  },
  ["BUTTERFLY"] = {
    ELF = "ithithe",
    GOBLIN = "nuxka",
    HUMAN = "loli",
    DWARF = "comnÃ­th"
  },
  ["BUTTON"] = {
    ELF = "vaca",
    GOBLIN = "uze",
    HUMAN = "atek",
    DWARF = "sidos"
  },
  ["BUZZARD"] = {
    ELF = "acithe",
    GOBLIN = "Ã¢ng",
    HUMAN = "jozi",
    DWARF = "setnek"
  },
  ["CACKLE"] = {
    ELF = "noca",
    GOBLIN = "urog",
    HUMAN = "ejÃ¡",
    DWARF = "ethbesh"
  },
  ["CAD"] = {
    ELF = "beyafe",
    GOBLIN = "an",
    HUMAN = "nupto",
    DWARF = "nug"
  },
  ["CAGE"] = {
    ELF = "ofÃºru",
    GOBLIN = "obtux",
    HUMAN = "tin",
    DWARF = "mokez"
  },
  ["CAKE"] = {
    ELF = "cefira",
    GOBLIN = "bogzut",
    HUMAN = "mispi",
    DWARF = "cÃ¶s"
  },
  ["CALL"] = {
    ELF = "mivere",
    GOBLIN = "nonu",
    HUMAN = "uce",
    DWARF = "idos"
  },
  ["CAMP"] = {
    ELF = "imenÃ©",
    GOBLIN = "ustthut",
    HUMAN = "muthe",
    DWARF = "ogÃ®k"
  },
  ["CANCER"] = {
    ELF = "mavi",
    GOBLIN = "gostat",
    HUMAN = "rism",
    DWARF = "utheg"
  },
  ["CANDLE"] = {
    ELF = "erela",
    GOBLIN = "gunsmom",
    HUMAN = "kofi",
    DWARF = "tÃ­lgil"
  },
  ["CANDY"] = {
    ELF = "lire",
    GOBLIN = "kumo",
    HUMAN = "medi",
    DWARF = "ebsas"
  },
  ["CANKER"] = {
    ELF = "remofe",
    GOBLIN = "nosmul",
    HUMAN = "ufsmat",
    DWARF = "lurak"
  },
  ["CANYON"] = {
    ELF = "gica",
    GOBLIN = "naza",
    HUMAN = "tequil",
    DWARF = "tobul"
  },
  ["CARNAGE"] = {
    ELF = "fathiri",
    GOBLIN = "uzet",
    HUMAN = "stipoth",
    DWARF = "ilush"
  },
  ["CASKET"] = {
    ELF = "radi",
    GOBLIN = "ostre",
    HUMAN = "nod",
    DWARF = "dÃ«nush"
  },
  ["CASTLE"] = {
    ELF = "tayo",
    GOBLIN = "zogast",
    HUMAN = "ithru",
    DWARF = "rimtar"
  },
  ["CAT"] = {
    ELF = "linÃ¬",
    GOBLIN = "sest",
    HUMAN = "usa",
    DWARF = "kun"
  },
  ["CAVE"] = {
    ELF = "garetho",
    GOBLIN = "omo",
    HUMAN = "ngethac",
    DWARF = "Ã¤s"
  },
  ["CELL"] = {
    ELF = "rufa",
    GOBLIN = "un",
    HUMAN = "umum",
    DWARF = "kiror"
  },
  ["CHAIN"] = {
    ELF = "osÃ©fi",
    GOBLIN = "ugo",
    HUMAN = "ekul",
    DWARF = "nicat"
  },
  ["CHANT"] = {
    ELF = "ayilo",
    GOBLIN = "slonu",
    HUMAN = "umci",
    DWARF = "onshen"
  },
  ["CHAOS"] = {
    ELF = "thevalo",
    GOBLIN = "Ã»d",
    HUMAN = "slibtu",
    DWARF = "rÃ«rith"
  },
  ["CHAMBER"] = {
    ELF = "zole",
    GOBLIN = "ngorug",
    HUMAN = "perom",
    DWARF = "mafol"
  },
  ["CHAR"] = {
    ELF = "imida",
    GOBLIN = "ustgu",
    HUMAN = "aquig",
    DWARF = "sid"
  },
  ["CHARM"] = {
    ELF = "methila",
    GOBLIN = "dÃ´ng",
    HUMAN = "mel",
    DWARF = "Ã¬tdÃ¹n"
  },
  ["CHILD"] = {
    ELF = "imi",
    GOBLIN = "tox",
    HUMAN = "shin",
    DWARF = "tilat"
  },
  ["CHILL"] = {
    ELF = "pini",
    GOBLIN = "xama",
    HUMAN = "nalki",
    DWARF = "Ã®tat"
  },
  ["CHIP_NOUN"] = {
    ELF = "casi",
    GOBLIN = "ngosmest",
    HUMAN = "ongi",
    DWARF = "egot"
  },
  ["CHIP_VERB"] = {
    ELF = "amirÃ­",
    GOBLIN = "ub",
    HUMAN = "sistru",
    DWARF = "dib"
  },
  ["CHIRP"] = {
    ELF = "rira",
    GOBLIN = "nub",
    HUMAN = "pib",
    DWARF = "oril"
  },
  ["CHOKE"] = {
    ELF = "oneca",
    GOBLIN = "slÃ«sla",
    HUMAN = "thrislat",
    DWARF = "bukog"
  },
  ["CHOP"] = {
    ELF = "riquethi",
    GOBLIN = "eg",
    HUMAN = "kupko",
    DWARF = "atot"
  },
  ["CHUCK"] = {
    ELF = "ladatha",
    GOBLIN = "dunosp",
    HUMAN = "cok",
    DWARF = "imik"
  },
  ["CINDER"] = {
    ELF = "wÃ¨me",
    GOBLIN = "uslo",
    HUMAN = "enmu",
    DWARF = "sudir"
  },
  ["CLAM"] = {
    ELF = "vera",
    GOBLIN = "ongkosm",
    HUMAN = "nubpo",
    DWARF = "odshith"
  },
  ["CLAP"] = {
    ELF = "ora",
    GOBLIN = "kuda",
    HUMAN = "cengi",
    DWARF = "rag"
  },
  ["CLASP"] = {
    ELF = "lama",
    GOBLIN = "ozad",
    HUMAN = "rÃ¡kfil",
    DWARF = "dodÃ³k"
  },
  ["CLAW"] = {
    ELF = "efÃ©",
    GOBLIN = "Ã»r",
    HUMAN = "acik",
    DWARF = "sinsot"
  },
  ["CLEAR"] = {
    ELF = "thema",
    GOBLIN = "ug",
    HUMAN = "ilid",
    DWARF = "es"
  },
  ["CLEARING"] = {
    ELF = "famime",
    GOBLIN = "ud",
    HUMAN = "ligir",
    DWARF = "dostob"
  },
  ["CLEAVE"] = {
    ELF = "rathÃ¬",
    GOBLIN = "ostÃ´k",
    HUMAN = "kud",
    DWARF = "gast"
  },
  ["CLING"] = {
    ELF = "nefuÃ¿e",
    GOBLIN = "usno",
    HUMAN = "gumun",
    DWARF = "Ã©lmeth"
  },
  ["CLOAK"] = {
    ELF = "newo",
    GOBLIN = "osmmuk",
    HUMAN = "iral",
    DWARF = "romlam"
  },
  ["CLOBBER"] = {
    ELF = "naci",
    GOBLIN = "Ã»sp",
    HUMAN = "ejed",
    DWARF = "avÃ©d"
  },
  ["CLOCK"] = {
    ELF = "arice",
    GOBLIN = "ostron",
    HUMAN = "ijam",
    DWARF = "darÃ¥l"
  },
  ["CLOD"] = {
    ELF = "idare",
    GOBLIN = "zusmob",
    HUMAN = "ted",
    DWARF = "Ã¢n"
  },
  ["CLOISTER"] = {
    ELF = "nethale",
    GOBLIN = "rÃ¶tstong",
    HUMAN = "coÃ±u",
    DWARF = "oddom"
  },
  ["CLOSET"] = {
    ELF = "madeci",
    GOBLIN = "snusnu",
    HUMAN = "ithev",
    DWARF = "zÃ¤gel"
  },
  ["CLUB"] = {
    ELF = "mepa",
    GOBLIN = "gan",
    HUMAN = "lulush",
    DWARF = "og"
  },
  ["CLUSTER"] = {
    ELF = "nali",
    GOBLIN = "gadu",
    HUMAN = "itke",
    DWARF = "shatag"
  },
  ["CLUTTER"] = {
    ELF = "ifeta",
    GOBLIN = "ozma",
    HUMAN = "rufo",
    DWARF = "om"
  },
  ["COBRA"] = {
    ELF = "vicira",
    GOBLIN = "gusslax",
    HUMAN = "nasÃ±ok",
    DWARF = "gisÃ«k"
  },
  ["COIL"] = {
    ELF = "yila",
    GOBLIN = "ngosm",
    HUMAN = "leti",
    DWARF = "balad"
  },
  ["COLD"] = {
    ELF = "efilÃ¹",
    GOBLIN = "sumtu",
    HUMAN = "nor",
    DWARF = "nekik"
  },
  ["COLOR"] = {
    ELF = "mima",
    GOBLIN = "zon",
    HUMAN = "rusna",
    DWARF = "dakas"
  },
  ["COMET"] = {
    ELF = "amizo",
    GOBLIN = "ngostÃ´z",
    HUMAN = "nadmi",
    DWARF = "dolek"
  },
  ["CONQUEROR"] = {
    ELF = "vacathi",
    GOBLIN = "uzod",
    HUMAN = "apuk",
    DWARF = "sog"
  },
  ["COOK"] = {
    ELF = "othi",
    GOBLIN = "kengku",
    HUMAN = "lem",
    DWARF = "rafar"
  },
  ["COVER"] = {
    ELF = "thefama",
    GOBLIN = "oslu",
    HUMAN = "opi",
    DWARF = "laltur"
  },
  ["COTTON"] = {
    ELF = "ethe",
    GOBLIN = "ongu",
    HUMAN = "thixil",
    DWARF = "Ã®keng"
  },
  ["COUPLE"] = {
    ELF = "ana",
    GOBLIN = "otÃ»st",
    HUMAN = "kamloc",
    DWARF = "dan"
  },
  ["CRAB"] = {
    ELF = "ditari",
    GOBLIN = "slalsto",
    HUMAN = "julosm",
    DWARF = "ozsit"
  },
  ["CRAWL"] = {
    ELF = "awidi",
    GOBLIN = "olo",
    HUMAN = "quiba",
    DWARF = "dunan"
  },
  ["CRAZE"] = {
    ELF = "amati",
    GOBLIN = "mogoz",
    HUMAN = "ithrek",
    DWARF = "uling"
  },
  ["CRAZY"] = {
    ELF = "malaÃ¿Ã¹",
    GOBLIN = "kagus",
    HUMAN = "nedor",
    DWARF = "dÃ®besh"
  },
  ["CREAM"] = {
    ELF = "yici",
    GOBLIN = "spost",
    HUMAN = "quogub",
    DWARF = "berath"
  },
  ["CREEK"] = {
    ELF = "thime",
    GOBLIN = "aspak",
    HUMAN = "giqua",
    DWARF = "zangin"
  },
  ["CREEP"] = {
    ELF = "coni",
    GOBLIN = "gudo",
    HUMAN = "sagam",
    DWARF = "shadkik"
  },
  ["CREEPY"] = {
    ELF = "cipone",
    GOBLIN = "noke",
    HUMAN = "culoc",
    DWARF = "innok"
  },
  ["CRESCENT"] = {
    ELF = "corire",
    GOBLIN = "otuz",
    HUMAN = "ebpel",
    DWARF = "vukcas"
  },
  ["CROSS_NOUN"] = {
    ELF = "arifi",
    GOBLIN = "sakor",
    HUMAN = "om",
    DWARF = "metul"
  },
  ["CROSS_VERB"] = {
    ELF = "cuna",
    GOBLIN = "aruz",
    HUMAN = "zov",
    DWARF = "than"
  },
  ["CROSS_ADJ"] = {
    ELF = "fafode",
    GOBLIN = "ram",
    HUMAN = "vistrok",
    DWARF = "gesul"
  },
  ["CROW"] = {
    ELF = "minaro",
    GOBLIN = "osok",
    HUMAN = "erthok",
    DWARF = "ustir"
  },
  ["CROWN"] = {
    ELF = "iminu",
    GOBLIN = "tello",
    HUMAN = "athis",
    DWARF = "torish"
  },
  ["CRUCIFY"] = {
    ELF = "afica",
    GOBLIN = "stun",
    HUMAN = "darek",
    DWARF = "memrut"
  },
  ["CRUMBLE"] = {
    ELF = "celedo",
    GOBLIN = "dasnur",
    HUMAN = "meral",
    DWARF = "usal"
  },
  ["CRUSH"] = {
    ELF = "utha",
    GOBLIN = "Ã¥d",
    HUMAN = "inut",
    DWARF = "Ã´m"
  },
  ["CRUSHER"] = {
    ELF = "athala",
    GOBLIN = "abu",
    HUMAN = "uret",
    DWARF = "angrir"
  },
  ["CRY"] = {
    ELF = "nunera",
    GOBLIN = "nobde",
    HUMAN = "cema",
    DWARF = "cagith"
  },
  ["CRYPT"] = {
    ELF = "lÃ²mifo",
    GOBLIN = "uktang",
    HUMAN = "gogol",
    DWARF = "momuz"
  },
  ["CRYSTAL"] = {
    ELF = "yÃ­lo",
    GOBLIN = "snusnud",
    HUMAN = "thimeth",
    DWARF = "zas"
  },
  ["CUDDLE"] = {
    ELF = "thefefe",
    GOBLIN = "sledsmuz",
    HUMAN = "orspa",
    DWARF = "deshlir"
  },
  ["CUDGEL"] = {
    ELF = "mane",
    GOBLIN = "usu",
    HUMAN = "apug",
    DWARF = "astesh"
  },
  ["CUP"] = {
    ELF = "dima",
    GOBLIN = "kux",
    HUMAN = "wem",
    DWARF = "Ã´fid"
  },
  ["CURSE"] = {
    ELF = "birÃ¨tha",
    GOBLIN = "ngokang",
    HUMAN = "ngopex",
    DWARF = "mothram"
  },
  ["CUT"] = {
    ELF = "raca",
    GOBLIN = "ostro",
    HUMAN = "uso",
    DWARF = "rÃ­t"
  },
  ["CYST"] = {
    ELF = "miyufa",
    GOBLIN = "abesp",
    HUMAN = "cÃ¡kuth",
    DWARF = "nolthag"
  },
  ["DANCE"] = {
    ELF = "rimame",
    GOBLIN = "mutog",
    HUMAN = "casser",
    DWARF = "matul"
  },
  ["DANGLE"] = {
    ELF = "fathe",
    GOBLIN = "speslu",
    HUMAN = "shimdo",
    DWARF = "irtir"
  },
  ["DANK"] = {
    ELF = "nawona",
    GOBLIN = "nassmu",
    HUMAN = "amam",
    DWARF = "unul"
  },
  ["DAGGER"] = {
    ELF = "acita",
    GOBLIN = "ulspa",
    HUMAN = "olith",
    DWARF = "urist"
  },
  ["DARK"] = {
    ELF = "mari",
    GOBLIN = "ustro",
    HUMAN = "tuth",
    DWARF = "umom"
  },
  ["DATE_FRUIT"] = {
    ELF = "iÃ¿i",
    GOBLIN = "xenak",
    HUMAN = "begu",
    DWARF = "dÃ«m"
  },
  ["DATE_VERB"] = {
    ELF = "rale",
    GOBLIN = "rusnung",
    HUMAN = "lon",
    DWARF = "lodel"
  },
  ["DAWN"] = {
    ELF = "alino",
    GOBLIN = "sagus",
    HUMAN = "thran",
    DWARF = "kodor"
  },
  ["DAY"] = {
    ELF = "ira",
    GOBLIN = "zordas",
    HUMAN = "len",
    DWARF = "alod"
  },
  ["DEAD"] = {
    ELF = "anaÃ¿a",
    GOBLIN = "Ã»stru",
    HUMAN = "muthro",
    DWARF = "nÃ¶kor"
  },
  ["DEAR"] = {
    ELF = "rani",
    GOBLIN = "umust",
    HUMAN = "ime",
    DWARF = "asen"
  },
  ["DEATH"] = {
    ELF = "rethi",
    GOBLIN = "os",
    HUMAN = "ura",
    DWARF = "rÃ¥sh"
  },
  ["DECAY"] = {
    ELF = "veno",
    GOBLIN = "namo",
    HUMAN = "methpu",
    DWARF = "ursas"
  },
  ["DECEIVER"] = {
    ELF = "vemini",
    GOBLIN = "damsto",
    HUMAN = "ulash",
    DWARF = "vakun"
  },
  ["DEEP"] = {
    ELF = "Ã¨na",
    GOBLIN = "sodor",
    HUMAN = "galka",
    DWARF = "thol"
  },
  ["DEER"] = {
    ELF = "liyÃ¬Ã¿i",
    GOBLIN = "unes",
    HUMAN = "keth",
    DWARF = "kizbiz"
  },
  ["DEMON"] = {
    ELF = "slevina",
    GOBLIN = "arstruk",
    HUMAN = "rohir",
    DWARF = "uthgÃºr"
  },
  ["DESPAIR"] = {
    ELF = "nopo",
    GOBLIN = "natong",
    HUMAN = "golsin",
    DWARF = "Ã´nor"
  },
  ["DESTROYER"] = {
    ELF = "carili",
    GOBLIN = "dutsmon",
    HUMAN = "datog",
    DWARF = "gar"
  },
  ["DESTRUCTION"] = {
    ELF = "lebatha",
    GOBLIN = "kud",
    HUMAN = "tuthav",
    DWARF = "terstum"
  },
  ["DEVIL"] = {
    ELF = "zecalo",
    GOBLIN = "azstrog",
    HUMAN = "osel",
    DWARF = "zagith"
  },
  ["DEVOURER"] = {
    ELF = "famolo",
    GOBLIN = "usmka",
    HUMAN = "stom",
    DWARF = "noshtath"
  },
  ["DINE"] = {
    ELF = "esi",
    GOBLIN = "ngubung",
    HUMAN = "izrol",
    DWARF = "ub"
  },
  ["DINNER"] = {
    ELF = "nabi",
    GOBLIN = "stebo",
    HUMAN = "queh",
    DWARF = "Ã¹k"
  },
  ["DIRT"] = {
    ELF = "orafi",
    GOBLIN = "zÃ¶t",
    HUMAN = "ubo",
    DWARF = "amur"
  },
  ["DITCH"] = {
    ELF = "nili",
    GOBLIN = "umu",
    HUMAN = "ubet",
    DWARF = "minran"
  },
  ["DOG"] = {
    ELF = "macetha",
    GOBLIN = "anot",
    HUMAN = "sheka",
    DWARF = "idar"
  },
  ["DOMESTIC"] = {
    ELF = "wotha",
    GOBLIN = "ongob",
    HUMAN = "hustra",
    DWARF = "rodnul"
  },
  ["DONKEY"] = {
    ELF = "ceriva",
    GOBLIN = "usnog",
    HUMAN = "tham",
    DWARF = "nuggad"
  },
  ["DOOM"] = {
    ELF = "emura",
    GOBLIN = "ngom",
    HUMAN = "urbed",
    DWARF = "okbod"
  },
  ["DOOR"] = {
    ELF = "beÃ¿a",
    GOBLIN = "sustgo",
    HUMAN = "as",
    DWARF = "tun"
  },
  ["DRAGON"] = {
    ELF = "vutheni",
    GOBLIN = "kusnath",
    HUMAN = "tamun",
    DWARF = "mÃ¥mgoz"
  },
  ["DRAIN"] = {
    ELF = "fana",
    GOBLIN = "rost",
    HUMAN = "gare",
    DWARF = "fak"
  },
  ["DRAWL"] = {
    ELF = "paru",
    GOBLIN = "strubu",
    HUMAN = "ogra",
    DWARF = "ogon"
  },
  ["DREG"] = {
    ELF = "ofetha",
    GOBLIN = "umstrux",
    HUMAN = "olek",
    DWARF = "rÃ«mrit"
  },
  ["DRESS_CLOTHING"] = {
    ELF = "mimire",
    GOBLIN = "gurÃ´r",
    HUMAN = "dether",
    DWARF = "stidest"
  },
  ["DRESS_GENERAL"] = {
    ELF = "alame",
    GOBLIN = "utgub",
    HUMAN = "upu",
    DWARF = "zag"
  },
  ["DRINKER"] = {
    ELF = "cime",
    GOBLIN = "asto",
    HUMAN = "mÃ¡s",
    DWARF = "kosak"
  },
  ["DRIP"] = {
    ELF = "cÃ©wi",
    GOBLIN = "storur",
    HUMAN = "kacu",
    DWARF = "sub"
  },
  ["DROOL"] = {
    ELF = "efano",
    GOBLIN = "xukong",
    HUMAN = "nocpur",
    DWARF = "shegum"
  },
  ["DROWNED"] = {
    ELF = "iÃ¿itho",
    GOBLIN = "xek",
    HUMAN = "burde",
    DWARF = "addor"
  },
  ["DRUM"] = {
    ELF = "maquaba",
    GOBLIN = "kun",
    HUMAN = "corud",
    DWARF = "talin"
  },
  ["DRY"] = {
    ELF = "sari",
    GOBLIN = "otsta",
    HUMAN = "ushix",
    DWARF = "zin"
  },
  ["DUMP"] = {
    ELF = "catha",
    GOBLIN = "korar",
    HUMAN = "ucshug",
    DWARF = "Ã¥mmeb"
  },
  ["DUMPLING"] = {
    ELF = "thinilu",
    GOBLIN = "sud",
    HUMAN = "thine",
    DWARF = "sakub"
  },
  ["DUNG"] = {
    ELF = "dadi",
    GOBLIN = "emxa",
    HUMAN = "rubsit",
    DWARF = "tig"
  },
  ["DUNGEON"] = {
    ELF = "nuwetha",
    GOBLIN = "bosa",
    HUMAN = "thudel",
    DWARF = "edir"
  },
  ["DUSK"] = {
    ELF = "nidela",
    GOBLIN = "zesmstum",
    HUMAN = "disem",
    DWARF = "tath"
  },
  ["DUST"] = {
    ELF = "arani",
    GOBLIN = "lozu",
    HUMAN = "oce",
    DWARF = "vesh"
  },
  ["DUTY"] = {
    ELF = "ida",
    GOBLIN = "ngumost",
    HUMAN = "mirding",
    DWARF = "etest"
  },
  ["DYE"] = {
    ELF = "afithi",
    GOBLIN = "osmu",
    HUMAN = "asseg",
    DWARF = "atÃ­r"
  },
  ["EAGLE"] = {
    ELF = "osime",
    GOBLIN = "kedusm",
    HUMAN = "ica",
    DWARF = "lorsÃ¯th"
  },
  ["EAR"] = {
    ELF = "eta",
    GOBLIN = "slusmbu",
    HUMAN = "tis",
    DWARF = "rir"
  },
  ["EAST"] = {
    ELF = "othana",
    GOBLIN = "zusle",
    HUMAN = "ponon",
    DWARF = "em"
  },
  ["EAT"] = {
    ELF = "mika",
    GOBLIN = "susmat",
    HUMAN = "ot",
    DWARF = "deb"
  },
  ["ECTO"] = {
    ELF = "anama",
    GOBLIN = "reku",
    HUMAN = "thren",
    DWARF = "shuthraz"
  },
  ["EEL"] = {
    ELF = "werima",
    GOBLIN = "usnos",
    HUMAN = "athrig",
    DWARF = "Ã¨shgor"
  },
  ["EERIE"] = {
    ELF = "elotha",
    GOBLIN = "Ã´l",
    HUMAN = "olis",
    DWARF = "rÃ¹kal"
  },
  ["EGG"] = {
    ELF = "amira",
    GOBLIN = "donsmok",
    HUMAN = "edi",
    DWARF = "acÃ¶b"
  },
  ["ELDER"] = {
    ELF = "aritha",
    GOBLIN = "zur",
    HUMAN = "elku",
    DWARF = "okir"
  },
  ["ENTRAILS"] = {
    ELF = "wÃ¨mini",
    GOBLIN = "dosmar",
    HUMAN = "thramak",
    DWARF = "arngish"
  },
  ["ETERNAL"] = {
    ELF = "eme",
    GOBLIN = "rusp",
    HUMAN = "opu",
    DWARF = "zilir"
  },
  ["EVER"] = {
    ELF = "ele",
    GOBLIN = "aslu",
    HUMAN = "op",
    DWARF = "im"
  },
  ["EVERLASTING"] = {
    ELF = "ema",
    GOBLIN = "or",
    HUMAN = "orub",
    DWARF = "Ã¯ssun"
  },
  ["EVERSEEING"] = {
    ELF = "nama",
    GOBLIN = "xesor",
    HUMAN = "shagtho",
    DWARF = "ilus"
  },
  ["EVIL"] = {
    ELF = "tharumi",
    GOBLIN = "Ã»sbu",
    HUMAN = "xubkib",
    DWARF = "gedor"
  },
  ["EXECUTE"] = {
    ELF = "quara",
    GOBLIN = "komsto",
    HUMAN = "slasfed",
    DWARF = "ramtak"
  },
  ["EXECUTIONER"] = {
    ELF = "thura",
    GOBLIN = "nestro",
    HUMAN = "cusic",
    DWARF = "sombith"
  },
  ["EYE"] = {
    ELF = "evi",
    GOBLIN = "mangdu",
    HUMAN = "ape",
    DWARF = "ker"
  },
  ["FACE"] = {
    ELF = "elinÃ­",
    GOBLIN = "esed",
    HUMAN = "lalgi",
    DWARF = "lÃ®nem"
  },
  ["FALL"] = {
    ELF = "enothÃ³",
    GOBLIN = "osku",
    HUMAN = "pop",
    DWARF = "umid"
  },
  ["FALSE"] = {
    ELF = "Ã¿ethari",
    GOBLIN = "gusm",
    HUMAN = "nelo",
    DWARF = "seth"
  },
  ["FAMINE"] = {
    ELF = "lenuse",
    GOBLIN = "rong",
    HUMAN = "ngersos",
    DWARF = "sogdol"
  },
  ["FANG"] = {
    ELF = "afe",
    GOBLIN = "omot",
    HUMAN = "cuthroz",
    DWARF = "shis"
  },
  ["FAT"] = {
    ELF = "rine",
    GOBLIN = "dusmxu",
    HUMAN = "omep",
    DWARF = "er"
  },
  ["FATAL"] = {
    ELF = "rofela",
    GOBLIN = "stosp",
    HUMAN = "thretel",
    DWARF = "odroz"
  },
  ["FATHER"] = {
    ELF = "ane",
    GOBLIN = "ngÃ´g",
    HUMAN = "alir",
    DWARF = "urem"
  },
  ["FEAR"] = {
    ELF = "meraca",
    GOBLIN = "dub",
    HUMAN = "curuk",
    DWARF = "nist"
  },
  ["FEAST"] = {
    ELF = "neli",
    GOBLIN = "Ã»z",
    HUMAN = "gipest",
    DWARF = "Ã³dad"
  },
  ["FETID"] = {
    ELF = "faÃ¿ithi",
    GOBLIN = "sospu",
    HUMAN = "gothte",
    DWARF = "lithrush"
  },
  ["FIEND"] = {
    ELF = "menari",
    GOBLIN = "zom",
    HUMAN = "quothest",
    DWARF = "zotir"
  },
  ["FIERCE"] = {
    ELF = "kenozÃ¬",
    GOBLIN = "saspspus",
    HUMAN = "adic",
    DWARF = "zikel"
  },
  ["FILTH"] = {
    ELF = "ciwa",
    GOBLIN = "reko",
    HUMAN = "setrub",
    DWARF = "zikÃ¢th"
  },
  ["FIN"] = {
    ELF = "tise",
    GOBLIN = "stuzang",
    HUMAN = "ino",
    DWARF = "stagshil"
  },
  ["FIND"] = {
    ELF = "ciri",
    GOBLIN = "Ã¶tda",
    HUMAN = "pumik",
    DWARF = "atÃ¶l"
  },
  ["FINGER"] = {
    ELF = "elera",
    GOBLIN = "zugstrux",
    HUMAN = "diso",
    DWARF = "Ã³k"
  },
  ["FIRE"] = {
    ELF = "inira",
    GOBLIN = "zedan",
    HUMAN = "usmok",
    DWARF = "ziril"
  },
  ["FIRST"] = {
    ELF = "ala",
    GOBLIN = "Ã¶t",
    HUMAN = "kise",
    DWARF = "uthar"
  },
  ["FISH_ANIMAL"] = {
    ELF = "thaci",
    GOBLIN = "otu",
    HUMAN = "amsir",
    DWARF = "tatlosh"
  },
  ["FISH_VERB"] = {
    ELF = "nenitÃ­",
    GOBLIN = "sposm",
    HUMAN = "edin",
    DWARF = "ngitkar"
  },
  ["FIST"] = {
    ELF = "cire",
    GOBLIN = "ror",
    HUMAN = "ac",
    DWARF = "dur"
  },
  ["FLAME"] = {
    ELF = "acathi",
    GOBLIN = "slakga",
    HUMAN = "accok",
    DWARF = "keshan"
  },
  ["FLANK"] = {
    ELF = "emero",
    GOBLIN = "bosda",
    HUMAN = "quadte",
    DWARF = "ned"
  },
  ["FLEA"] = {
    ELF = "lefe",
    GOBLIN = "ango",
    HUMAN = "namnge",
    DWARF = "eststek"
  },
  ["FLESH"] = {
    ELF = "leci",
    GOBLIN = "etkÃ»k",
    HUMAN = "ammen",
    DWARF = "ar"
  },
  ["FLING"] = {
    ELF = "Ã²ciyÃ¬",
    GOBLIN = "zoslo",
    HUMAN = "asna",
    DWARF = "Ã«tul"
  },
  ["FLOOD"] = {
    ELF = "wikira",
    GOBLIN = "oda",
    HUMAN = "nonu",
    DWARF = "lÃ¥luth"
  },
  ["FLOWER"] = {
    ELF = "ima",
    GOBLIN = "resm",
    HUMAN = "testri",
    DWARF = "totmon"
  },
  ["FLUTE"] = {
    ELF = "nÃ¨mile",
    GOBLIN = "ongum",
    HUMAN = "ras",
    DWARF = "bem"
  },
  ["FLY_ANIMAL"] = {
    ELF = "yetine",
    GOBLIN = "atu",
    HUMAN = "ngÃ¡thi",
    DWARF = "fenglel"
  },
  ["FLY_VERB"] = {
    ELF = "efili",
    GOBLIN = "Ã»n",
    HUMAN = "aÃ±u",
    DWARF = "gigin"
  },
  ["FOCUS"] = {
    ELF = "enÃ©",
    GOBLIN = "rosmnu",
    HUMAN = "ahdo",
    DWARF = "atham"
  },
  ["FOG"] = {
    ELF = "oda",
    GOBLIN = "xob",
    HUMAN = "ared",
    DWARF = "amug"
  },
  ["FOOL"] = {
    ELF = "quinefa",
    GOBLIN = "ustrÃ¢",
    HUMAN = "tibep",
    DWARF = "cabnul"
  },
  ["FOOT"] = {
    ELF = "aro",
    GOBLIN = "ostrul",
    HUMAN = "jal",
    DWARF = "nog"
  },
  ["FOREST"] = {
    ELF = "mina",
    GOBLIN = "udast",
    HUMAN = "lesno",
    DWARF = "fotthor"
  },
  ["FORK"] = {
    ELF = "iva",
    GOBLIN = "tolto",
    HUMAN = "lastrik",
    DWARF = "Ã¬ltang"
  },
  ["FORTIFY"] = {
    ELF = "acene",
    GOBLIN = "osma",
    HUMAN = "uvno",
    DWARF = "dumed"
  },
  ["FORTRESS"] = {
    ELF = "abeco",
    GOBLIN = "snusp",
    HUMAN = "thrathdad",
    DWARF = "geshud"
  },
  ["FRAGILE"] = {
    ELF = "rimati",
    GOBLIN = "ngosud",
    HUMAN = "ric",
    DWARF = "inglaz"
  },
  ["FRAGMENT"] = {
    ELF = "thesa",
    GOBLIN = "ustba",
    HUMAN = "pimut",
    DWARF = "Ã©zneth"
  },
  ["FRAME"] = {
    ELF = "cÃºcima",
    GOBLIN = "ob",
    HUMAN = "struslot",
    DWARF = "tiklom"
  },
  ["FRAY"] = {
    ELF = "ithafe",
    GOBLIN = "Ã¤s",
    HUMAN = "esut",
    DWARF = "Ã¯sir"
  },
  ["FREE"] = {
    ELF = "ethÃ©da",
    GOBLIN = "sostu",
    HUMAN = "rama",
    DWARF = "eshim"
  },
  ["FRENZY"] = {
    ELF = "camoÃ¿e",
    GOBLIN = "roslast",
    HUMAN = "oxul",
    DWARF = "lumash"
  },
  ["FREEZE"] = {
    ELF = "thetifÃ¬",
    GOBLIN = "gam",
    HUMAN = "opoc",
    DWARF = "gishdist"
  },
  ["FRILL"] = {
    ELF = "mithidi",
    GOBLIN = "renus",
    HUMAN = "shessat",
    DWARF = "thÃ®das"
  },
  ["FROG"] = {
    ELF = "amimÃ³",
    GOBLIN = "uxus",
    HUMAN = "ihhi",
    DWARF = "enog"
  },
  ["FRUIT"] = {
    ELF = "ile",
    GOBLIN = "utmak",
    HUMAN = "par",
    DWARF = "dozeb"
  },
  ["FUNGUS"] = {
    ELF = "arari",
    GOBLIN = "Ã«smor",
    HUMAN = "meplul",
    DWARF = "muz"
  },
  ["FUR"] = {
    ELF = "narena",
    GOBLIN = "mot",
    HUMAN = "ume",
    DWARF = "Ã¢st"
  },
  ["GALL"] = {
    ELF = "lefide",
    GOBLIN = "enggÃ´",
    HUMAN = "marat",
    DWARF = "dushig"
  },
  ["GAME"] = {
    ELF = "mene",
    GOBLIN = "zadxe",
    HUMAN = "erab",
    DWARF = "bakat"
  },
  ["GARISH"] = {
    ELF = "lifi",
    GOBLIN = "luslul",
    HUMAN = "galsek",
    DWARF = "shistat"
  },
  ["GARLIC"] = {
    ELF = "nefefi",
    GOBLIN = "ot",
    HUMAN = "imec",
    DWARF = "goral"
  },
  ["GARNISH"] = {
    ELF = "fefa",
    GOBLIN = "kast",
    HUMAN = "abuth",
    DWARF = "kÃ¨bmak"
  },
  ["GATE"] = {
    ELF = "iÃ¿ema",
    GOBLIN = "dÃ»nguk",
    HUMAN = "kir",
    DWARF = "inod"
  },
  ["GAUNT"] = {
    ELF = "foce",
    GOBLIN = "az",
    HUMAN = "mosh",
    DWARF = "zisur"
  },
  ["GAZE"] = {
    ELF = "temame",
    GOBLIN = "spoxom",
    HUMAN = "cikul",
    DWARF = "list"
  },
  ["GEAR"] = {
    ELF = "fathala",
    GOBLIN = "sosleng",
    HUMAN = "ago",
    DWARF = "olon"
  },
  ["GERBIL"] = {
    ELF = "nithi",
    GOBLIN = "goksta",
    HUMAN = "ithrit",
    DWARF = "Ã«rtong"
  },
  ["GHOST"] = {
    ELF = "oreme",
    GOBLIN = "engror",
    HUMAN = "tacnu",
    DWARF = "ngotol"
  },
  ["GHOUL"] = {
    ELF = "fecawi",
    GOBLIN = "osnun",
    HUMAN = "reko",
    DWARF = "kolad"
  },
  ["GIFT"] = {
    ELF = "sema",
    GOBLIN = "espo",
    HUMAN = "kadi",
    DWARF = "egen"
  },
  ["GILL"] = {
    ELF = "dethe",
    GOBLIN = "stongun",
    HUMAN = "buqui",
    DWARF = "rÃºbal"
  },
  ["GIRDLE"] = {
    ELF = "emitho",
    GOBLIN = "oxoz",
    HUMAN = "bil",
    DWARF = "gintar"
  },
  ["GLAND"] = {
    ELF = "lolathe",
    GOBLIN = "gosmsex",
    HUMAN = "spugac",
    DWARF = "figul"
  },
  ["GLAZE"] = {
    ELF = "fifÃ­",
    GOBLIN = "ul",
    HUMAN = "cango",
    DWARF = "fikod"
  },
  ["GLEN"] = {
    ELF = "idala",
    GOBLIN = "asnur",
    HUMAN = "zin",
    DWARF = "bebmal"
  },
  ["GLIDE"] = {
    ELF = "vari",
    GOBLIN = "ora",
    HUMAN = "urde",
    DWARF = "bavast"
  },
  ["GLIMMER"] = {
    ELF = "pili",
    GOBLIN = "ong",
    HUMAN = "ener",
    DWARF = "kÃ¥tdir"
  },
  ["GLISTEN"] = {
    ELF = "ali",
    GOBLIN = "odstron",
    HUMAN = "ices",
    DWARF = "Ã©thes"
  },
  ["GLOSS"] = {
    ELF = "nÃ¬no",
    GOBLIN = "uram",
    HUMAN = "em",
    DWARF = "igest"
  },
  ["GLOVE"] = {
    ELF = "athida",
    GOBLIN = "deng",
    HUMAN = "durpul",
    DWARF = "reg"
  },
  ["GLUTTON"] = {
    ELF = "leweme",
    GOBLIN = "rusm",
    HUMAN = "uquir",
    DWARF = "ubur"
  },
  ["GOAT"] = {
    ELF = "efafi",
    GOBLIN = "orang",
    HUMAN = "apsong",
    DWARF = "belbez"
  },
  ["GOD"] = {
    ELF = "ama",
    GOBLIN = "usp",
    HUMAN = "anoth",
    DWARF = "nÃ²m"
  },
  ["GOD-FORSAKEN"] = {
    ELF = "ulire",
    GOBLIN = "togu",
    HUMAN = "lek",
    DWARF = "bunsoth"
  },
  ["GOLD"] = {
    ELF = "ithi",
    GOBLIN = "ongong",
    HUMAN = "abli",
    DWARF = "limul"
  },
  ["GOOSE"] = {
    ELF = "abime",
    GOBLIN = "us",
    HUMAN = "jathbi",
    DWARF = "kurig"
  },
  ["GORE"] = {
    ELF = "racenu",
    GOBLIN = "oddo",
    HUMAN = "odang",
    DWARF = "ugzol"
  },
  ["GORGE_NOUN"] = {
    ELF = "acithi",
    GOBLIN = "ezung",
    HUMAN = "us",
    DWARF = "erib"
  },
  ["GORGE_VERB"] = {
    ELF = "etathu",
    GOBLIN = "nolsto",
    HUMAN = "thedle",
    DWARF = "Ã®gam"
  },
  ["GRAIN"] = {
    ELF = "eni",
    GOBLIN = "noto",
    HUMAN = "copnut",
    DWARF = "mas"
  },
  ["GRAND"] = {
    ELF = "fafo",
    GOBLIN = "spostza",
    HUMAN = "darmad",
    DWARF = "zugob"
  },
  ["GRAPE"] = {
    ELF = "pocace",
    GOBLIN = "tat",
    HUMAN = "sothro",
    DWARF = "mashus"
  },
  ["GRASS"] = {
    ELF = "enena",
    GOBLIN = "struxe",
    HUMAN = "kege",
    DWARF = "isin"
  },
  ["GRAVE"] = {
    ELF = "rufithi",
    GOBLIN = "orgu",
    HUMAN = "gamo",
    DWARF = "mondÃ»l"
  },
  ["GREASE"] = {
    ELF = "ware",
    GOBLIN = "mukong",
    HUMAN = "otsu",
    DWARF = "siz"
  },
  ["GREAT"] = {
    ELF = "apaca",
    GOBLIN = "snuz",
    HUMAN = "umon",
    DWARF = "sarÃ m"
  },
  ["GREED"] = {
    ELF = "rofane",
    GOBLIN = "zuspzeb",
    HUMAN = "kostru",
    DWARF = "dal"
  },
  ["GREEN"] = {
    ELF = "liba",
    GOBLIN = "astru",
    HUMAN = "el",
    DWARF = "omer"
  },
  ["GRIFFON"] = {
    ELF = "sinaru",
    GOBLIN = "oxdu",
    HUMAN = "kajeth",
    DWARF = "sumun"
  },
  ["GRILL"] = {
    ELF = "fenÃ¬tho",
    GOBLIN = "zot",
    HUMAN = "cec",
    DWARF = "gommuk"
  },
  ["GRIM"] = {
    ELF = "ucadi",
    GOBLIN = "ux",
    HUMAN = "apru",
    DWARF = "usith"
  },
  ["GRIND"] = {
    ELF = "lote",
    GOBLIN = "nÃªsnub",
    HUMAN = "thetud",
    DWARF = "nerrid"
  },
  ["GRIP"] = {
    ELF = "casena",
    GOBLIN = "slon",
    HUMAN = "citu",
    DWARF = "zÃ¡god"
  },
  ["GRISTLE"] = {
    ELF = "rinÃ²we",
    GOBLIN = "smaspest",
    HUMAN = "slepon",
    DWARF = "mithmis"
  },
  ["GRIZZLE"] = {
    ELF = "caqui",
    GOBLIN = "utux",
    HUMAN = "damso",
    DWARF = "enol"
  },
  ["GROVE"] = {
    ELF = "alala",
    GOBLIN = "guzel",
    HUMAN = "Ã±imma",
    DWARF = "munÃ¨st"
  },
  ["GROW"] = {
    ELF = "ame",
    GOBLIN = "Ã¤n",
    HUMAN = "rin",
    DWARF = "bol"
  },
  ["GROWL"] = {
    ELF = "ula",
    GOBLIN = "kudo",
    HUMAN = "dothan",
    DWARF = "Ã»z"
  },
  ["GROWTH"] = {
    ELF = "mame",
    GOBLIN = "ngon",
    HUMAN = "busbel",
    DWARF = "bÃ¥l"
  },
  ["GRUB"] = {
    ELF = "cathe",
    GOBLIN = "oxosp",
    HUMAN = "gut",
    DWARF = "sitheb"
  },
  ["GUARD"] = {
    ELF = "ino",
    GOBLIN = "totsnost",
    HUMAN = "ocgi",
    DWARF = "duthnur"
  },
  ["GUILE"] = {
    ELF = "alece",
    GOBLIN = "kaza",
    HUMAN = "quelge",
    DWARF = "ilbÃ¥d"
  },
  ["GUISE"] = {
    ELF = "nire",
    GOBLIN = "ummu",
    HUMAN = "sahthet",
    DWARF = "rurast"
  },
  ["GUT"] = {
    ELF = "cetha",
    GOBLIN = "zumzust",
    HUMAN = "ngok",
    DWARF = "suton"
  },
  ["GUTTER"] = {
    ELF = "cafafi",
    GOBLIN = "on",
    HUMAN = "sasmcith",
    DWARF = "nuglush"
  },
  ["HAG"] = {
    ELF = "ciriko",
    GOBLIN = "zastrur",
    HUMAN = "agwa",
    DWARF = "ulthush"
  },
  ["HAIR"] = {
    ELF = "rera",
    GOBLIN = "esmast",
    HUMAN = "ad",
    DWARF = "razes"
  },
  ["HAIRY"] = {
    ELF = "leri",
    GOBLIN = "nosno",
    HUMAN = "edet",
    DWARF = "bistÃ¶k"
  },
  ["HAME"] = {
    ELF = "thifami",
    GOBLIN = "oru",
    HUMAN = "rilstud",
    DWARF = "Ã¨zum"
  },
  ["HAMMER"] = {
    ELF = "Ã¿eri",
    GOBLIN = "ospum",
    HUMAN = "ongu",
    DWARF = "nil"
  },
  ["HAMMERER"] = {
    ELF = "alara",
    GOBLIN = "spar",
    HUMAN = "gibam",
    DWARF = "Ã¹nil"
  },
  ["HAND"] = {
    ELF = "raya",
    GOBLIN = "ngam",
    HUMAN = "Ã¡m",
    DWARF = "otad"
  },
  ["HANDY"] = {
    ELF = "acethe",
    GOBLIN = "lose",
    HUMAN = "aslas",
    DWARF = "oddet"
  },
  ["HARE"] = {
    ELF = "iri",
    GOBLIN = "sluto",
    HUMAN = "setduk",
    DWARF = "thetdel"
  },
  ["HARVEST"] = {
    ELF = "ika",
    GOBLIN = "Ã¥st",
    HUMAN = "gustem",
    DWARF = "golud"
  },
  ["HARVEST_VERB"] = {
    ELF = "civila",
    GOBLIN = "oso",
    HUMAN = "zoku",
    DWARF = "Ã»d"
  },
  ["HATCHET"] = {
    ELF = "lece",
    GOBLIN = "ono",
    HUMAN = "Ã±ethu",
    DWARF = "kadol"
  },
  ["HATE"] = {
    ELF = "efacÃ¬",
    GOBLIN = "stosbÃ»b",
    HUMAN = "atac",
    DWARF = "lur"
  },
  ["HAUNT"] = {
    ELF = "momi",
    GOBLIN = "smumxu",
    HUMAN = "tuthid",
    DWARF = "dumur"
  },
  ["HAWK"] = {
    ELF = "senama",
    GOBLIN = "smuga",
    HUMAN = "jathrur",
    DWARF = "aknÃ»n"
  },
  ["HAY"] = {
    ELF = "ayame",
    GOBLIN = "uga",
    HUMAN = "thel",
    DWARF = "otel"
  },
  ["HEAD"] = {
    ELF = "Ã­ne",
    GOBLIN = "ostam",
    HUMAN = "aru",
    DWARF = "ser"
  },
  ["HEART"] = {
    ELF = "enira",
    GOBLIN = "osmat",
    HUMAN = "usan",
    DWARF = "zanor"
  },
  ["HEARTH"] = {
    ELF = "ibame",
    GOBLIN = "ad",
    HUMAN = "mothror",
    DWARF = "ur"
  },
  ["HEATHER"] = {
    ELF = "themiyi",
    GOBLIN = "nganuz",
    HUMAN = "egesh",
    DWARF = "bokbon"
  },
  ["HEDGE"] = {
    ELF = "ralila",
    GOBLIN = "slÃ«su",
    HUMAN = "hob",
    DWARF = "Ã¨fim"
  },
  ["HELL"] = {
    ELF = "mÃ©faÃ¿o",
    GOBLIN = "gozru",
    HUMAN = "shoneth",
    DWARF = "shash"
  },
  ["HELM"] = {
    ELF = "came",
    GOBLIN = "zuslo",
    HUMAN = "ersi",
    DWARF = "zon"
  },
  ["HERO"] = {
    ELF = "arido",
    GOBLIN = "spunog",
    HUMAN = "usmen",
    DWARF = "obur"
  },
  ["HEX"] = {
    ELF = "necate",
    GOBLIN = "aslot",
    HUMAN = "othri",
    DWARF = "banik"
  },
  ["HIDE"] = {
    ELF = "cÃ³ce",
    GOBLIN = "obruk",
    HUMAN = "rakbin",
    DWARF = "sebÃ¯r"
  },
  ["HIDEOUS"] = {
    ELF = "bÃ¬ri",
    GOBLIN = "streras",
    HUMAN = "pewtha",
    DWARF = "lirlez"
  },
  ["HIGH"] = {
    ELF = "imama",
    GOBLIN = "aku",
    HUMAN = "sast",
    DWARF = "erlin"
  },
  ["HILL"] = {
    ELF = "lÃ¨ma",
    GOBLIN = "bostu",
    HUMAN = "apap",
    DWARF = "inen"
  },
  ["HIP"] = {
    ELF = "amori",
    GOBLIN = "kad",
    HUMAN = "uda",
    DWARF = "Ã¥mÃ¢t"
  },
  ["HOARY"] = {
    ELF = "fica",
    GOBLIN = "otbu",
    HUMAN = "ziz",
    DWARF = "goster"
  },
  ["HOBBLE"] = {
    ELF = "epipe",
    GOBLIN = "ngut",
    HUMAN = "thiso",
    DWARF = "kunon"
  },
  ["HOG"] = {
    ELF = "Ã¿ara",
    GOBLIN = "snam",
    HUMAN = "celo",
    DWARF = "tarag"
  },
  ["HOLY"] = {
    ELF = "elo",
    GOBLIN = "luxam",
    HUMAN = "mon",
    DWARF = "kiron"
  },
  ["HOIST"] = {
    ELF = "larÃ²",
    GOBLIN = "aspung",
    HUMAN = "ipom",
    DWARF = "lilum"
  },
  ["HOLE"] = {
    ELF = "cona",
    GOBLIN = "ana",
    HUMAN = "kul",
    DWARF = "oggez"
  },
  ["HOME"] = {
    ELF = "elomi",
    GOBLIN = "udung",
    HUMAN = "umcos",
    DWARF = "bom"
  },
  ["HONEY"] = {
    ELF = "arifÃ¨",
    GOBLIN = "stoz",
    HUMAN = "someg",
    DWARF = "stetÃ¡r"
  },
  ["HOOD"] = {
    ELF = "luthama",
    GOBLIN = "setu",
    HUMAN = "kusut",
    DWARF = "sikel"
  },
  ["HOOF"] = {
    ELF = "fÃ¬ma",
    GOBLIN = "slum",
    HUMAN = "ret",
    DWARF = "unnos"
  },
  ["HOP_NOUN"] = {
    ELF = "lelÃ©",
    GOBLIN = "asm",
    HUMAN = "siru",
    DWARF = "kisul"
  },
  ["HOP_VERB"] = {
    ELF = "ayefi",
    GOBLIN = "angnu",
    HUMAN = "buh",
    DWARF = "ikus"
  },
  ["HORN"] = {
    ELF = "Ã­lime",
    GOBLIN = "era",
    HUMAN = "iskak",
    DWARF = "sheget"
  },
  ["HORSE"] = {
    ELF = "remÃ¬ni",
    GOBLIN = "smuz",
    HUMAN = "mimap",
    DWARF = "famthut"
  },
  ["HOUND"] = {
    ELF = "cami",
    GOBLIN = "onÃ«s",
    HUMAN = "cek",
    DWARF = "rorung"
  },
  ["HOWL"] = {
    ELF = "ola",
    GOBLIN = "nosost",
    HUMAN = "omli",
    DWARF = "idor"
  },
  ["HUG"] = {
    ELF = "ina",
    GOBLIN = "susp",
    HUMAN = "thomod",
    DWARF = "enur"
  },
  ["HUM"] = {
    ELF = "vora",
    GOBLIN = "utnu",
    HUMAN = "nongos",
    DWARF = "kur"
  },
  ["HUNGER"] = {
    ELF = "ume",
    GOBLIN = "esno",
    HUMAN = "ubac",
    DWARF = "fokÃ¡sh"
  },
  ["HUSTLE"] = {
    ELF = "narowi",
    GOBLIN = "umo",
    HUMAN = "istrir",
    DWARF = "vostaz"
  },
  ["ICE"] = {
    ELF = "ocima",
    GOBLIN = "uslang",
    HUMAN = "isdi",
    DWARF = "ushil"
  },
  ["IDLE"] = {
    ELF = "newa",
    GOBLIN = "esrox",
    HUMAN = "oto",
    DWARF = "gumÃ¹r"
  },
  ["IDOL"] = {
    ELF = "athaca",
    GOBLIN = "rur",
    HUMAN = "ikim",
    DWARF = "ular"
  },
  ["ILL"] = {
    ELF = "vawume",
    GOBLIN = "Ã¥tÃ´z",
    HUMAN = "usluh",
    DWARF = "enen"
  },
  ["IMPURE"] = {
    ELF = "urila",
    GOBLIN = "uxom",
    HUMAN = "Ã±olpu",
    DWARF = "goshÃ®st"
  },
  ["INCENSE"] = {
    ELF = "thone",
    GOBLIN = "ungo",
    HUMAN = "mab",
    DWARF = "Ã¢zkob"
  },
  ["INCH"] = {
    ELF = "nipa",
    GOBLIN = "ngustÃ»",
    HUMAN = "kem",
    DWARF = "meb"
  },
  ["INK"] = {
    ELF = "forile",
    GOBLIN = "ngÃ»lo",
    HUMAN = "escu",
    DWARF = "likot"
  },
  ["INN"] = {
    ELF = "ifisa",
    GOBLIN = "okaz",
    HUMAN = "nese",
    DWARF = "stÃ«tnin"
  },
  ["INSANITY"] = {
    ELF = "Ã¿aralo",
    GOBLIN = "naslo",
    HUMAN = "zulen",
    DWARF = "zarut"
  },
  ["INVISIBLE"] = {
    ELF = "arali",
    GOBLIN = "slug",
    HUMAN = "nulo",
    DWARF = "nelzur"
  },
  ["IRON"] = {
    ELF = "icori",
    GOBLIN = "dusna",
    HUMAN = "uzin",
    DWARF = "datan"
  },
  ["ITCH"] = {
    ELF = "rithi",
    GOBLIN = "mut",
    HUMAN = "ohid",
    DWARF = "tabmik"
  },
  ["IVY"] = {
    ELF = "salÃ³",
    GOBLIN = "stÃ«tso",
    HUMAN = "lema",
    DWARF = "rinal"
  },
  ["JACK"] = {
    ELF = "lati",
    GOBLIN = "uro",
    HUMAN = "gagu",
    DWARF = "ebgok"
  },
  ["JACKAL"] = {
    ELF = "apufi",
    GOBLIN = "em",
    HUMAN = "baktur",
    DWARF = "soshosh"
  },
  ["JAUNDICE"] = {
    ELF = "fesluyi",
    GOBLIN = "stroso",
    HUMAN = "defel",
    DWARF = "bukshon"
  },
  ["JAW"] = {
    ELF = "nisa",
    GOBLIN = "zureng",
    HUMAN = "ugrad",
    DWARF = "stÃ®gil"
  },
  ["JEST"] = {
    ELF = "tede",
    GOBLIN = "Ã¥smum",
    HUMAN = "bistkash",
    DWARF = "lumen"
  },
  ["JOKE"] = {
    ELF = "athini",
    GOBLIN = "ule",
    HUMAN = "pundik",
    DWARF = "maton"
  },
  ["JUGGLE"] = {
    ELF = "becaro",
    GOBLIN = "gex",
    HUMAN = "thratpin",
    DWARF = "abol"
  },
  ["JUICE"] = {
    ELF = "fiva",
    GOBLIN = "usnar",
    HUMAN = "mup",
    DWARF = "cim"
  },
  ["JUNGLE"] = {
    ELF = "covema",
    GOBLIN = "rÃ¢bab",
    HUMAN = "wimad",
    DWARF = "egath"
  },
  ["JUST"] = {
    ELF = "leÃ¿a",
    GOBLIN = "aka",
    HUMAN = "takru",
    DWARF = "imketh"
  },
  ["JUSTIFY"] = {
    ELF = "thepolu",
    GOBLIN = "uspax",
    HUMAN = "amgis",
    DWARF = "ilned"
  },
  ["KEEPER"] = {
    ELF = "sinu",
    GOBLIN = "ol",
    HUMAN = "nushrat",
    DWARF = "zuden"
  },
  ["KEG"] = {
    ELF = "Ã¨be",
    GOBLIN = "Ã«slun",
    HUMAN = "aquos",
    DWARF = "emtan"
  },
  ["KEY"] = {
    ELF = "ferame",
    GOBLIN = "exzas",
    HUMAN = "gel",
    DWARF = "edÃ«m"
  },
  ["KINDNESS"] = {
    ELF = "ileda",
    GOBLIN = "slusne",
    HUMAN = "lin",
    DWARF = "nosÃ®m"
  },
  ["KILLER"] = {
    ELF = "macofi",
    GOBLIN = "ngosnud",
    HUMAN = "cishrat",
    DWARF = "vagÃºsh"
  },
  ["KISS"] = {
    ELF = "tima",
    GOBLIN = "snong",
    HUMAN = "furi",
    DWARF = "alis"
  },
  ["KING"] = {
    ELF = "afedo",
    GOBLIN = "zozlo",
    HUMAN = "deng",
    DWARF = "etar"
  },
  ["KNEAD"] = {
    ELF = "yathi",
    GOBLIN = "sot",
    HUMAN = "mÃ¡rbok",
    DWARF = "inshot"
  },
  ["KNIFE"] = {
    ELF = "ceta",
    GOBLIN = "ngesosp",
    HUMAN = "hok",
    DWARF = "zasit"
  },
  ["KNIGHT"] = {
    ELF = "cavÃ¨re",
    GOBLIN = "kod",
    HUMAN = "rane",
    DWARF = "arzes"
  },
  ["KNIT"] = {
    ELF = "nanathe",
    GOBLIN = "strosnu",
    HUMAN = "pika",
    DWARF = "Ã¤bor"
  },
  ["KNOT"] = {
    ELF = "cithasi",
    GOBLIN = "Ã»st",
    HUMAN = "mukca",
    DWARF = "oth"
  },
  ["LACE"] = {
    ELF = "arane",
    GOBLIN = "ngok",
    HUMAN = "pethit",
    DWARF = "vakist"
  },
  ["LAKE"] = {
    ELF = "Ã¿onali",
    GOBLIN = "smespu",
    HUMAN = "hode",
    DWARF = "ner"
  },
  ["LARD"] = {
    ELF = "muthe",
    GOBLIN = "gÃ¶sp",
    HUMAN = "kislir",
    DWARF = "bul"
  },
  ["LARK"] = {
    ELF = "sidaya",
    GOBLIN = "baspu",
    HUMAN = "innu",
    DWARF = "Ã¬ddor"
  },
  ["LARVA"] = {
    ELF = "boniti",
    GOBLIN = "ustru",
    HUMAN = "eslim",
    DWARF = "onam"
  },
  ["LAST"] = {
    ELF = "aba",
    GOBLIN = "asmba",
    HUMAN = "oshok",
    DWARF = "ulol"
  },
  ["LAW"] = {
    ELF = "mera",
    GOBLIN = "stod",
    HUMAN = "nimu",
    DWARF = "toral"
  },
  ["LAZY"] = {
    ELF = "nere",
    GOBLIN = "umrÃ´k",
    HUMAN = "gawaw",
    DWARF = "omoth"
  },
  ["LEADER"] = {
    ELF = "raneci",
    GOBLIN = "Ã¶la",
    HUMAN = "sacath",
    DWARF = "erar"
  },
  ["LEAF"] = {
    ELF = "ale",
    GOBLIN = "uko",
    HUMAN = "aso",
    DWARF = "govos"
  },
  ["LEAK"] = {
    ELF = "Ã¨yile",
    GOBLIN = "susm",
    HUMAN = "genpud",
    DWARF = "orab"
  },
  ["LEAN"] = {
    ELF = "eri",
    GOBLIN = "smuspzu",
    HUMAN = "mistrad",
    DWARF = "dalkam"
  },
  ["LEECH"] = {
    ELF = "awathi",
    GOBLIN = "axson",
    HUMAN = "quigos",
    DWARF = "subol"
  },
  ["LEGEND"] = {
    ELF = "liceva",
    GOBLIN = "olzul",
    HUMAN = "en",
    DWARF = "gomath"
  },
  ["LENS"] = {
    ELF = "dena",
    GOBLIN = "ez",
    HUMAN = "lum",
    DWARF = "cerol"
  },
  ["LEOPARD"] = {
    ELF = "icemÃ¬",
    GOBLIN = "utol",
    HUMAN = "upur",
    DWARF = "mingkil"
  },
  ["LEPER"] = {
    ELF = "emothe",
    GOBLIN = "ostrasm",
    HUMAN = "strathge",
    DWARF = "detthost"
  },
  ["LEPROSY"] = {
    ELF = "Ã¿acada",
    GOBLIN = "kuza",
    HUMAN = "isthrisp",
    DWARF = "rerik"
  },
  ["LETTER"] = {
    ELF = "Ã¿ora",
    GOBLIN = "engo",
    HUMAN = "cil",
    DWARF = "lolor"
  },
  ["LIE"] = {
    ELF = "liceÃ¿i",
    GOBLIN = "smunstu",
    HUMAN = "mothi",
    DWARF = "os"
  },
  ["LIGHT"] = {
    ELF = "aÃ¿eli",
    GOBLIN = "asne",
    HUMAN = "milu",
    DWARF = "istam"
  },
  ["LIGHTNING"] = {
    ELF = "thefÃ¬ra",
    GOBLIN = "uslu",
    HUMAN = "gathre",
    DWARF = "giken"
  },
  ["LIMB"] = {
    ELF = "ilÃ©",
    GOBLIN = "otos",
    HUMAN = "uci",
    DWARF = "od"
  },
  ["LIP"] = {
    ELF = "eneya",
    GOBLIN = "ubon",
    HUMAN = "or",
    DWARF = "mengmad"
  },
  ["LISTEN"] = {
    ELF = "edinu",
    GOBLIN = "otsmo",
    HUMAN = "alkoc",
    DWARF = "Ã¢mid"
  },
  ["LIZARD"] = {
    ELF = "cimathi",
    GOBLIN = "asp",
    HUMAN = "ramac",
    DWARF = "bungek"
  },
  ["LOBSTER"] = {
    ELF = "ruÃ¿ava",
    GOBLIN = "ospun",
    HUMAN = "duslud",
    DWARF = "zedot"
  },
  ["LOCK"] = {
    ELF = "icala",
    GOBLIN = "sposmo",
    HUMAN = "gisep",
    DWARF = "thak"
  },
  ["LONE"] = {
    ELF = "osi",
    GOBLIN = "gangox",
    HUMAN = "uÃ±am",
    DWARF = "tetÃ³th"
  },
  ["LONG"] = {
    ELF = "beresi",
    GOBLIN = "xom",
    HUMAN = "inid",
    DWARF = "romek"
  },
  ["LOOT"] = {
    ELF = "tireve",
    GOBLIN = "aspo",
    HUMAN = "thramad",
    DWARF = "utir"
  },
  ["LORD"] = {
    ELF = "rete",
    GOBLIN = "tormuk",
    HUMAN = "kar",
    DWARF = "Ã¯lul"
  },
  ["LOST"] = {
    ELF = "lena",
    GOBLIN = "mak",
    HUMAN = "noÃ±i",
    DWARF = "uleng"
  },
  ["LOUSE"] = {
    ELF = "lenipe",
    GOBLIN = "baru",
    HUMAN = "slupi",
    DWARF = "sosmil"
  },
  ["LOVE"] = {
    ELF = "enela",
    GOBLIN = "rato",
    HUMAN = "sana",
    DWARF = "aval"
  },
  ["LOW"] = {
    ELF = "rafethe",
    GOBLIN = "omag",
    HUMAN = "tolon",
    DWARF = "lushÃ²b"
  },
  ["LUNCH"] = {
    ELF = "equelu",
    GOBLIN = "spakzo",
    HUMAN = "obu",
    DWARF = "asin"
  },
  ["LUNG"] = {
    ELF = "lave",
    GOBLIN = "bostra",
    HUMAN = "sino",
    DWARF = "vunom"
  },
  ["LURID"] = {
    ELF = "rali",
    GOBLIN = "snospu",
    HUMAN = "usÃ±ow",
    DWARF = "vurtib"
  },
  ["LURCH"] = {
    ELF = "ethÃºni",
    GOBLIN = "kuk",
    HUMAN = "radsol",
    DWARF = "gukil"
  },
  ["LURK"] = {
    ELF = "moba",
    GOBLIN = "spunngu",
    HUMAN = "quogot",
    DWARF = "dimol"
  },
  ["LUSH"] = {
    ELF = "nÃ³queme",
    GOBLIN = "spad",
    HUMAN = "ibor",
    DWARF = "lelgas"
  },
  ["LUST"] = {
    ELF = "nÃ¬thari",
    GOBLIN = "sulud",
    HUMAN = "slek",
    DWARF = "nethgÃ¶n"
  },
  ["LUTE"] = {
    ELF = "fale",
    GOBLIN = "nusgoz",
    HUMAN = "oÃ±ec",
    DWARF = "itur"
  },
  ["LYRIC"] = {
    ELF = "lapama",
    GOBLIN = "lomno",
    HUMAN = "athrab",
    DWARF = "avan"
  },
  ["MAGGOT"] = {
    ELF = "ezÃ©li",
    GOBLIN = "stug",
    HUMAN = "jeg",
    DWARF = "mingus"
  },
  ["MAGIC"] = {
    ELF = "isila",
    GOBLIN = "slÃ¶l",
    HUMAN = "eri",
    DWARF = "aroth"
  },
  ["MAN"] = {
    ELF = "onino",
    GOBLIN = "ngorÃ»g",
    HUMAN = "abo",
    DWARF = "udos"
  },
  ["MANGE"] = {
    ELF = "mathe",
    GOBLIN = "aru",
    HUMAN = "dungda",
    DWARF = "imust"
  },
  ["MANY"] = {
    ELF = "eda",
    GOBLIN = "ek",
    HUMAN = "taca",
    DWARF = "shÃ mman"
  },
  ["MARSH"] = {
    ELF = "imÃ²la",
    GOBLIN = "kest",
    HUMAN = "luko",
    DWARF = "rinmol"
  },
  ["MARTYR"] = {
    ELF = "relÃ¬mi",
    GOBLIN = "mutku",
    HUMAN = "orma",
    DWARF = "muzish"
  },
  ["MASTER"] = {
    ELF = "ithera",
    GOBLIN = "Ã¢s",
    HUMAN = "siÃ±ur",
    DWARF = "kÃ´n"
  },
  ["MAW"] = {
    ELF = "iwo",
    GOBLIN = "ozuz",
    HUMAN = "udma",
    DWARF = "stul"
  },
  ["MEAD"] = {
    ELF = "tiwuthi",
    GOBLIN = "ger",
    HUMAN = "tode",
    DWARF = "thash"
  },
  ["MEADOW"] = {
    ELF = "pari",
    GOBLIN = "stobux",
    HUMAN = "ethba",
    DWARF = "kenis"
  },
  ["MEAL_DOM"] = {
    ELF = "cithi",
    GOBLIN = "lule",
    HUMAN = "lonel",
    DWARF = "fathkal"
  },
  ["MEAL_GROUND"] = {
    ELF = "thethÃ©fa",
    GOBLIN = "xanÃ«",
    HUMAN = "pode",
    DWARF = "inob"
  },
  ["MEAT"] = {
    ELF = "lethiro",
    GOBLIN = "smozÃ»",
    HUMAN = "Ã¡tu",
    DWARF = "igril"
  },
  ["MEDITATION"] = {
    ELF = "neba",
    GOBLIN = "gotkol",
    HUMAN = "aba",
    DWARF = "an"
  },
  ["MELLOW"] = {
    ELF = "nowo",
    GOBLIN = "zusmuz",
    HUMAN = "paÃ±ad",
    DWARF = "unob"
  },
  ["MENACE"] = {
    ELF = "sofipÃ¹",
    GOBLIN = "kutsmob",
    HUMAN = "eslul",
    DWARF = "nalthish"
  },
  ["MESS"] = {
    ELF = "nÃ­letha",
    GOBLIN = "smodu",
    HUMAN = "wolok",
    DWARF = "ostÃ«sh"
  },
  ["METAL"] = {
    ELF = "lethi",
    GOBLIN = "snusm",
    HUMAN = "rigu",
    DWARF = "kel"
  },
  ["MIDNIGHT"] = {
    ELF = "mevena",
    GOBLIN = "estrur",
    HUMAN = "unzo",
    DWARF = "eddaz"
  },
  ["MIGHTY"] = {
    ELF = "thiyira",
    GOBLIN = "ostost",
    HUMAN = "kalsi",
    DWARF = "ekur"
  },
  ["MIGHTINESS"] = {
    ELF = "avithe",
    GOBLIN = "rustrom",
    HUMAN = "kakpoth",
    DWARF = "arÃ¢l"
  },
  ["MILE"] = {
    ELF = "ide",
    GOBLIN = "ngustuk",
    HUMAN = "dehit",
    DWARF = "shar"
  },
  ["MINCE"] = {
    ELF = "caca",
    GOBLIN = "bosm",
    HUMAN = "cuslo",
    DWARF = "rimuk"
  },
  ["MIND"] = {
    ELF = "sede",
    GOBLIN = "ugsmez",
    HUMAN = "mubo",
    DWARF = "ottan"
  },
  ["MINION"] = {
    ELF = "mafa",
    GOBLIN = "snanspex",
    HUMAN = "etdil",
    DWARF = "shagul"
  },
  ["MIRROR"] = {
    ELF = "opeya",
    GOBLIN = "Ã¤tkust",
    HUMAN = "doto",
    DWARF = "Ã²nul"
  },
  ["MISERY"] = {
    ELF = "mamica",
    GOBLIN = "uksox",
    HUMAN = "gofeng",
    DWARF = "egeth"
  },
  ["MIST"] = {
    ELF = "enure",
    GOBLIN = "guslo",
    HUMAN = "sitsu",
    DWARF = "sÃ´d"
  },
  ["MITE"] = {
    ELF = "lotheye",
    GOBLIN = "en",
    HUMAN = "stumeb",
    DWARF = "dusak"
  },
  ["MOLD"] = {
    ELF = "edimi",
    GOBLIN = "totÃ¢s",
    HUMAN = "thrireg",
    DWARF = "ovus"
  },
  ["MOLE"] = {
    ELF = "seye",
    GOBLIN = "utÃ´st",
    HUMAN = "bezbin",
    DWARF = "gomÃ²k"
  },
  ["MOLTEN"] = {
    ELF = "mesica",
    GOBLIN = "odes",
    HUMAN = "deso",
    DWARF = "stesok"
  },
  ["MONKEY"] = {
    ELF = "rithÃ©",
    GOBLIN = "lam",
    HUMAN = "taksmo",
    DWARF = "vankÃ¥b"
  },
  ["MOON"] = {
    ELF = "anaye",
    GOBLIN = "zusla",
    HUMAN = "oku",
    DWARF = "Ã¯lon"
  },
  ["MONGER"] = {
    ELF = "mirala",
    GOBLIN = "mostrosp",
    HUMAN = "huthra",
    DWARF = "odÃªs"
  },
  ["MOTH"] = {
    ELF = "Ã¬nevi",
    GOBLIN = "atan",
    HUMAN = "dunem",
    DWARF = "alen"
  },
  ["MOTHER"] = {
    ELF = "elÃ©de",
    GOBLIN = "ozod",
    HUMAN = "rithma",
    DWARF = "bobrur"
  },
  ["MOUSE"] = {
    ELF = "yali",
    GOBLIN = "nexed",
    HUMAN = "gegi",
    DWARF = "stoling"
  },
  ["MOUTH"] = {
    ELF = "ela",
    GOBLIN = "oslÃ¶t",
    HUMAN = "ite",
    DWARF = "dum"
  },
  ["MUCK"] = {
    ELF = "corowa",
    GOBLIN = "nokast",
    HUMAN = "juwog",
    DWARF = "zagstok"
  },
  ["MUD"] = {
    ELF = "salapa",
    GOBLIN = "gob",
    HUMAN = "vum",
    DWARF = "ol"
  },
  ["MUFFIN"] = {
    ELF = "ilafe",
    GOBLIN = "ostu",
    HUMAN = "memim",
    DWARF = "gatis"
  },
  ["MULE"] = {
    ELF = "efama",
    GOBLIN = "ner",
    HUMAN = "tolmo",
    DWARF = "udler"
  },
  ["MUNCH"] = {
    ELF = "amafi",
    GOBLIN = "zut",
    HUMAN = "pibo",
    DWARF = "adesh"
  },
  ["MURDER"] = {
    ELF = "rathi",
    GOBLIN = "ustol",
    HUMAN = "gulgud",
    DWARF = "usÃ¢n"
  },
  ["MUSH"] = {
    ELF = "nathe",
    GOBLIN = "smozuz",
    HUMAN = "eslas",
    DWARF = "kavud"
  },
  ["MUSHROOM"] = {
    ELF = "oba",
    GOBLIN = "smul",
    HUMAN = "bolli",
    DWARF = "kirun"
  },
  ["MUSIC"] = {
    ELF = "sanera",
    GOBLIN = "bagost",
    HUMAN = "joÃ±u",
    DWARF = "shasad"
  },
  ["MYSTERY"] = {
    ELF = "vulo",
    GOBLIN = "as",
    HUMAN = "radir",
    DWARF = "shoveth"
  },
  ["MYTH"] = {
    ELF = "moÃ¿o",
    GOBLIN = "angstur",
    HUMAN = "xem",
    DWARF = "lathon"
  },
  ["NAIL"] = {
    ELF = "thÃ¨di",
    GOBLIN = "olnge",
    HUMAN = "nato",
    DWARF = "um"
  },
  ["NASTY"] = {
    ELF = "rele",
    GOBLIN = "gunzo",
    HUMAN = "udngi",
    DWARF = "thubil"
  },
  ["NATURE"] = {
    ELF = "amala",
    GOBLIN = "busm",
    HUMAN = "evhol",
    DWARF = "egom"
  },
  ["NECRO"] = {
    ELF = "athoma",
    GOBLIN = "got",
    HUMAN = "nir",
    DWARF = "ugith"
  },
  ["NEGATIVE"] = {
    ELF = "mori",
    GOBLIN = "snuto",
    HUMAN = "sogul",
    DWARF = "ngutug"
  },
  ["NEGATE"] = {
    ELF = "ocithe",
    GOBLIN = "osu",
    HUMAN = "iggith",
    DWARF = "kez"
  },
  ["NEO"] = {
    ELF = "ami",
    GOBLIN = "solu",
    HUMAN = "amo",
    DWARF = "lÃ¤rim"
  },
  ["NEST"] = {
    ELF = "arima",
    GOBLIN = "smugsasp",
    HUMAN = "ade",
    DWARF = "ikÃ»l"
  },
  ["NESTLE"] = {
    ELF = "cina",
    GOBLIN = "boz",
    HUMAN = "rarses",
    DWARF = "semtom"
  },
  ["NET"] = {
    ELF = "ecate",
    GOBLIN = "strugu",
    HUMAN = "isi",
    DWARF = "kib"
  },
  ["NETTLE"] = {
    ELF = "finele",
    GOBLIN = "ngudgu",
    HUMAN = "catig",
    DWARF = "rotik"
  },
  ["NEW"] = {
    ELF = "lila",
    GOBLIN = "nodluz",
    HUMAN = "engi",
    DWARF = "ir"
  },
  ["NEWT"] = {
    ELF = "risemi",
    GOBLIN = "oge",
    HUMAN = "sospin",
    DWARF = "stosÃªth"
  },
  ["NIBBLE"] = {
    ELF = "yade",
    GOBLIN = "kog",
    HUMAN = "estem",
    DWARF = "kezol"
  },
  ["NIGHT"] = {
    ELF = "lithÃ©me",
    GOBLIN = "anu",
    HUMAN = "kulur",
    DWARF = "anan"
  },
  ["NIGHTMARE"] = {
    ELF = "oquarÃ­",
    GOBLIN = "bÃ¥x",
    HUMAN = "cÃ¡ccast",
    DWARF = "disuth"
  },
  ["NOBLE"] = {
    ELF = "ramu",
    GOBLIN = "dÃ¶sta",
    HUMAN = "hal",
    DWARF = "rÃ®thol"
  },
  ["NOOSE"] = {
    ELF = "marice",
    GOBLIN = "ube",
    HUMAN = "usit",
    DWARF = "tezul"
  },
  ["NORTH"] = {
    ELF = "Ã©mara",
    GOBLIN = "oslo",
    HUMAN = "cuthom",
    DWARF = "irol"
  },
  ["NOSE"] = {
    ELF = "era",
    GOBLIN = "atog",
    HUMAN = "uknol",
    DWARF = "otam"
  },
  ["NULL"] = {
    ELF = "nafa",
    GOBLIN = "smast",
    HUMAN = "nopor",
    DWARF = "rodÃ¯m"
  },
  ["NUMBER"] = {
    ELF = "noletha",
    GOBLIN = "rusnut",
    HUMAN = "idur",
    DWARF = "nunok"
  },
  ["NURTURE"] = {
    ELF = "una",
    GOBLIN = "uxrosp",
    HUMAN = "duqueh",
    DWARF = "umel"
  },
  ["NUT"] = {
    ELF = "apasi",
    GOBLIN = "stasoz",
    HUMAN = "sas",
    DWARF = "ishlum"
  },
  ["OAK"] = {
    ELF = "lulo",
    GOBLIN = "osÃ´",
    HUMAN = "ecen",
    DWARF = "kin"
  },
  ["OAR"] = {
    ELF = "aditha",
    GOBLIN = "akusm",
    HUMAN = "itvid",
    DWARF = "mebzuth"
  },
  ["OAT"] = {
    ELF = "rifu",
    GOBLIN = "dalag",
    HUMAN = "ceslaz",
    DWARF = "usib"
  },
  ["OBLIVION"] = {
    ELF = "taritha",
    GOBLIN = "xan",
    HUMAN = "zitha",
    DWARF = "nar"
  },
  ["OCEAN"] = {
    ELF = "romi",
    GOBLIN = "strabo",
    HUMAN = "sota",
    DWARF = "migrur"
  },
  ["OLD"] = {
    ELF = "vado",
    GOBLIN = "tokxe",
    HUMAN = "runa",
    DWARF = "egar"
  },
  ["OMEN"] = {
    ELF = "oroni",
    GOBLIN = "slospu",
    HUMAN = "rabin",
    DWARF = "dakon"
  },
  ["ONE"] = {
    ELF = "ena",
    GOBLIN = "toxu",
    HUMAN = "sive",
    DWARF = "lod"
  },
  ["ONE_PREF"] = {
    ELF = "ime",
    GOBLIN = "obngot",
    HUMAN = "ist",
    DWARF = "nir"
  },
  ["ONION"] = {
    ELF = "mecifa",
    GOBLIN = "nubkam",
    HUMAN = "peklod",
    DWARF = "anÃ¶n"
  },
  ["OOZE"] = {
    ELF = "neca",
    GOBLIN = "ak",
    HUMAN = "zebu",
    DWARF = "muved"
  },
  ["OPEN"] = {
    ELF = "Ã¬ba",
    GOBLIN = "uxnu",
    HUMAN = "ule",
    DWARF = "am"
  },
  ["ORB"] = {
    ELF = "niwora",
    GOBLIN = "uka",
    HUMAN = "mesm",
    DWARF = "vabÃ´k"
  },
  ["OVER"] = {
    ELF = "ani",
    GOBLIN = "ox",
    HUMAN = "in",
    DWARF = "Ã¡g"
  },
  ["OWL"] = {
    ELF = "necalo",
    GOBLIN = "Ã¤do",
    HUMAN = "Ã¡gen",
    DWARF = "ritas"
  },
  ["OX"] = {
    ELF = "cile",
    GOBLIN = "ustspu",
    HUMAN = "opte",
    DWARF = "udril"
  },
  ["PACK"] = {
    ELF = "sethe",
    GOBLIN = "slux",
    HUMAN = "lipi",
    DWARF = "shigÃ³s"
  },
  ["PAD_NOUN"] = {
    ELF = "lemi",
    GOBLIN = "ostÃª",
    HUMAN = "oko",
    DWARF = "dÃ¡thnes"
  },
  ["PAD_VERB"] = {
    ELF = "wani",
    GOBLIN = "nud",
    HUMAN = "wumu",
    DWARF = "Ã¢gez"
  },
  ["PAGE"] = {
    ELF = "epe",
    GOBLIN = "smox",
    HUMAN = "anir",
    DWARF = "mÃ¶rul"
  },
  ["PAIN"] = {
    ELF = "lÃ²cara",
    GOBLIN = "omur",
    HUMAN = "sungoth",
    DWARF = "zulash"
  },
  ["PAINT"] = {
    ELF = "bila",
    GOBLIN = "estu",
    HUMAN = "mater",
    DWARF = "logem"
  },
  ["PALE"] = {
    ELF = "yefiri",
    GOBLIN = "ngorub",
    HUMAN = "ele",
    DWARF = "abal"
  },
  ["PALM"] = {
    ELF = "mimi",
    GOBLIN = "lubÃ¶m",
    HUMAN = "esme",
    DWARF = "kulin"
  },
  ["PANT"] = {
    ELF = "thifa",
    GOBLIN = "zol",
    HUMAN = "rujit",
    DWARF = "lerom"
  },
  ["PANTHER"] = {
    ELF = "rÃ©nuna",
    GOBLIN = "spuzsux",
    HUMAN = "dixil",
    DWARF = "gatin"
  },
  ["PANTS"] = {
    ELF = "nive",
    GOBLIN = "buse",
    HUMAN = "posek",
    DWARF = "ul"
  },
  ["PAPER"] = {
    ELF = "yane",
    GOBLIN = "eru",
    HUMAN = "ecod",
    DWARF = "monom"
  },
  ["PEACE"] = {
    ELF = "ero",
    GOBLIN = "zub",
    HUMAN = "bewa",
    DWARF = "bisÃ³l"
  },
  ["PEACH"] = {
    ELF = "quemi",
    GOBLIN = "musnu",
    HUMAN = "smige",
    DWARF = "ginok"
  },
  ["PEPPER"] = {
    ELF = "tithithi",
    GOBLIN = "ugud",
    HUMAN = "tukstis",
    DWARF = "rumred"
  },
  ["PHLEGM"] = {
    ELF = "wothana",
    GOBLIN = "xest",
    HUMAN = "spothrib",
    DWARF = "ugeth"
  },
  ["PIG"] = {
    ELF = "sano",
    GOBLIN = "dul",
    HUMAN = "pum",
    DWARF = "thuveg"
  },
  ["PIT"] = {
    ELF = "nimo",
    GOBLIN = "slÃ¶mod",
    HUMAN = "uta",
    DWARF = "gor"
  },
  ["PITCH"] = {
    ELF = "kecewa",
    GOBLIN = "uxun",
    HUMAN = "stihpa",
    DWARF = "damol"
  },
  ["PLAGUE"] = {
    ELF = "weri",
    GOBLIN = "snodub",
    HUMAN = "maga",
    DWARF = "elcur"
  },
  ["PLANT"] = {
    ELF = "mana",
    GOBLIN = "tusnas",
    HUMAN = "ona",
    DWARF = "erok"
  },
  ["PLANTER"] = {
    ELF = "eyeli",
    GOBLIN = "ogÃ¶",
    HUMAN = "apup",
    DWARF = "tok"
  },
  ["PLOT"] = {
    ELF = "ranitha",
    GOBLIN = "ngunga",
    HUMAN = "didde",
    DWARF = "Ã®m"
  },
  ["POCKET_NOUN"] = {
    ELF = "nele",
    GOBLIN = "kunsme",
    HUMAN = "gal",
    DWARF = "rÃ¨t"
  },
  ["POCKET_VERB"] = {
    ELF = "cimere",
    GOBLIN = "Ã¶z",
    HUMAN = "threz",
    DWARF = "shoner"
  },
  ["POISON"] = {
    ELF = "uthimi",
    GOBLIN = "stozu",
    HUMAN = "quazi",
    DWARF = "inrus"
  },
  ["PORTAL"] = {
    ELF = "cama",
    GOBLIN = "aslo",
    HUMAN = "imo",
    DWARF = "mistÃªm"
  },
  ["POWER"] = {
    ELF = "anÃ²va",
    GOBLIN = "slatsu",
    HUMAN = "zotho",
    DWARF = "midor"
  },
  ["PRANK"] = {
    ELF = "lana",
    GOBLIN = "lub",
    HUMAN = "kudpa",
    DWARF = "nilgin"
  },
  ["PREGNANT"] = {
    ELF = "imeva",
    GOBLIN = "dumo",
    HUMAN = "kupe",
    DWARF = "merir"
  },
  ["PRIDE"] = {
    ELF = "fene",
    GOBLIN = "nog",
    HUMAN = "thÃ¡b",
    DWARF = "nikuz"
  },
  ["PRIEST"] = {
    ELF = "melela",
    GOBLIN = "xunox",
    HUMAN = "upi",
    DWARF = "kamuk"
  },
  ["PRIM"] = {
    ELF = "coquani",
    GOBLIN = "ossnus",
    HUMAN = "strelas",
    DWARF = "enal"
  },
  ["PRIME"] = {
    ELF = "omi",
    GOBLIN = "ngospa",
    HUMAN = "aga",
    DWARF = "zÃ¨ler"
  },
  ["PRIMITIVE"] = {
    ELF = "leru",
    GOBLIN = "goslol",
    HUMAN = "hod",
    DWARF = "stibbom"
  },
  ["PROFANE"] = {
    ELF = "fÃ­thaca",
    GOBLIN = "ukge",
    HUMAN = "stithngat",
    DWARF = "vildang"
  },
  ["PROPHECY"] = {
    ELF = "etha",
    GOBLIN = "sÃ»ttu",
    HUMAN = "acath",
    DWARF = "arkoth"
  },
  ["PROPHET"] = {
    ELF = "ethi",
    GOBLIN = "ala",
    HUMAN = "pibang",
    DWARF = "lashÃ«d"
  },
  ["PROWL"] = {
    ELF = "covace",
    GOBLIN = "susla",
    HUMAN = "katga",
    DWARF = "kasith"
  },
  ["PUKE"] = {
    ELF = "raÃ¿afa",
    GOBLIN = "xungÃ´",
    HUMAN = "bitrak",
    DWARF = "ngathsesh"
  },
  ["PULL"] = {
    ELF = "yupe",
    GOBLIN = "xosno",
    HUMAN = "og",
    DWARF = "tashem"
  },
  ["PULLEY"] = {
    ELF = "ureli",
    GOBLIN = "ustÃ´t",
    HUMAN = "penoc",
    DWARF = "besmar"
  },
  ["PULP"] = {
    ELF = "rifi",
    GOBLIN = "gugo",
    HUMAN = "ushmal",
    DWARF = "furgig"
  },
  ["PUNCH"] = {
    ELF = "cova",
    GOBLIN = "sÃ¤sp",
    HUMAN = "otir",
    DWARF = "nÃ´nub"
  },
  ["PURPLE"] = {
    ELF = "lÃ²nethu",
    GOBLIN = "xus",
    HUMAN = "urom",
    DWARF = "rushrul"
  },
  ["PUS"] = {
    ELF = "pÃ­ware",
    GOBLIN = "ostrÃ¶t",
    HUMAN = "vutu",
    DWARF = "megob"
  },
  ["PUTRID"] = {
    ELF = "letheca",
    GOBLIN = "snut",
    HUMAN = "slismu",
    DWARF = "uvir"
  },
  ["QUAKE"] = {
    ELF = "ratha",
    GOBLIN = "ngaxa",
    HUMAN = "kothvir",
    DWARF = "Ã¹shrir"
  },
  ["QUEEN"] = {
    ELF = "evala",
    GOBLIN = "odgas",
    HUMAN = "ashÃ¡b",
    DWARF = "esrel"
  },
  ["QUICK"] = {
    ELF = "emi",
    GOBLIN = "slonÃ¢n",
    HUMAN = "nelti",
    DWARF = "bukÃ¨t"
  },
  ["QUILL"] = {
    ELF = "asi",
    GOBLIN = "kuxngul",
    HUMAN = "suque",
    DWARF = "nimak"
  },
  ["RABBIT"] = {
    ELF = "anale",
    GOBLIN = "badan",
    HUMAN = "obler",
    DWARF = "lestus"
  },
  ["RABBLE"] = {
    ELF = "naquithe",
    GOBLIN = "xug",
    HUMAN = "johek",
    DWARF = "fullut"
  },
  ["RACE_GROUP"] = {
    ELF = "nina",
    GOBLIN = "ozlu",
    HUMAN = "rodem",
    DWARF = "arkim"
  },
  ["RACE_VERB"] = {
    ELF = "Ã¨bire",
    GOBLIN = "smoza",
    HUMAN = "tosi",
    DWARF = "imsal"
  },
  ["RACK"] = {
    ELF = "memica",
    GOBLIN = "smas",
    HUMAN = "erod",
    DWARF = "led"
  },
  ["RAG"] = {
    ELF = "dema",
    GOBLIN = "uzor",
    HUMAN = "edri",
    DWARF = "unib"
  },
  ["RAGE"] = {
    ELF = "ritho",
    GOBLIN = "ospu",
    HUMAN = "strir",
    DWARF = "ron"
  },
  ["RAIN"] = {
    ELF = "imere",
    GOBLIN = "ugok",
    HUMAN = "sporro",
    DWARF = "udar"
  },
  ["RAKE"] = {
    ELF = "nafe",
    GOBLIN = "smuslo",
    HUMAN = "ronum",
    DWARF = "borush"
  },
  ["RAM"] = {
    ELF = "Ã­lathe",
    GOBLIN = "ngukez",
    HUMAN = "goto",
    DWARF = "detes"
  },
  ["RAMPAGE"] = {
    ELF = "baslata",
    GOBLIN = "snos",
    HUMAN = "dahbul",
    DWARF = "umoz"
  },
  ["RANDOM"] = {
    ELF = "yÃ¨refa",
    GOBLIN = "smorusp",
    HUMAN = "zumdol",
    DWARF = "serkib"
  },
  ["RANSACK"] = {
    ELF = "ludÃ¨",
    GOBLIN = "smoslu",
    HUMAN = "gastmar",
    DWARF = "vudthar"
  },
  ["RAPTOR"] = {
    ELF = "cethire",
    GOBLIN = "xÃ»ku",
    HUMAN = "tislur",
    DWARF = "razot"
  },
  ["RAT"] = {
    ELF = "thapa",
    GOBLIN = "spÃ¶dgÃ´z",
    HUMAN = "othur",
    DWARF = "atem"
  },
  ["RAUNCH"] = {
    ELF = "fÃ¬fema",
    GOBLIN = "Ã´m",
    HUMAN = "bobe",
    DWARF = "ezuk"
  },
  ["RAVAGER"] = {
    ELF = "methi",
    GOBLIN = "ubest",
    HUMAN = "kedram",
    DWARF = "vozbel"
  },
  ["RAVEN"] = {
    ELF = "ceca",
    GOBLIN = "rosp",
    HUMAN = "tuma",
    DWARF = "toltot"
  },
  ["RAW"] = {
    ELF = "yeque",
    GOBLIN = "tuxum",
    HUMAN = "racon",
    DWARF = "nÃ¤r"
  },
  ["RAZOR"] = {
    ELF = "avathe",
    GOBLIN = "lusspu",
    HUMAN = "setoc",
    DWARF = "stukos"
  },
  ["RED"] = {
    ELF = "niÃ¿ira",
    GOBLIN = "tur",
    HUMAN = "kasp",
    DWARF = "ang"
  },
  ["REGAL"] = {
    ELF = "lithi",
    GOBLIN = "duka",
    HUMAN = "iro",
    DWARF = "nuden"
  },
  ["REIGN"] = {
    ELF = "vimeba",
    GOBLIN = "kusÃ»n",
    HUMAN = "Ã¡g",
    DWARF = "ikud"
  },
  ["REIN"] = {
    ELF = "reli",
    GOBLIN = "nusnost",
    HUMAN = "gisla",
    DWARF = "memad"
  },
  ["REND"] = {
    ELF = "feca",
    GOBLIN = "usmzug",
    HUMAN = "sunre",
    DWARF = "eshik"
  },
  ["RIDER"] = {
    ELF = "rile",
    GOBLIN = "ngÃ¶n",
    HUMAN = "gite",
    DWARF = "emgash"
  },
  ["RIM"] = {
    ELF = "niti",
    GOBLIN = "ukung",
    HUMAN = "pilat",
    DWARF = "tirist"
  },
  ["RING_OBJECT"] = {
    ELF = "mithu",
    GOBLIN = "utok",
    HUMAN = "curo",
    DWARF = "athel"
  },
  ["RING_SOUND"] = {
    ELF = "revÃ©",
    GOBLIN = "ungong",
    HUMAN = "siÃ±a",
    DWARF = "seng"
  },
  ["RIP"] = {
    ELF = "seca",
    GOBLIN = "sasmar",
    HUMAN = "thretoh",
    DWARF = "osdin"
  },
  ["RIPE"] = {
    ELF = "elu",
    GOBLIN = "odo",
    HUMAN = "cilom",
    DWARF = "ethram"
  },
  ["RIPPER"] = {
    ELF = "pÃ¹tha",
    GOBLIN = "smosp",
    HUMAN = "jiclÃ¡sh",
    DWARF = "kamut"
  },
  ["RISE"] = {
    ELF = "evane",
    GOBLIN = "orÃ»sp",
    HUMAN = "jir",
    DWARF = "locun"
  },
  ["RITE"] = {
    ELF = "nepema",
    GOBLIN = "zurusp",
    HUMAN = "stralir",
    DWARF = "selor"
  },
  ["RIVER"] = {
    ELF = "mimale",
    GOBLIN = "Ã¶btasp",
    HUMAN = "omba",
    DWARF = "igÃ«r"
  },
  ["ROCK"] = {
    ELF = "athe",
    GOBLIN = "ereg",
    HUMAN = "ur",
    DWARF = "id"
  },
  ["ROGUE"] = {
    ELF = "birelo",
    GOBLIN = "snazog",
    HUMAN = "esthun",
    DWARF = "astÃ¥s"
  },
  ["ROMANCE"] = {
    ELF = "lidava",
    GOBLIN = "luru",
    HUMAN = "bengel",
    DWARF = "Ã¢bir"
  },
  ["ROOM"] = {
    ELF = "imira",
    GOBLIN = "xustxu",
    HUMAN = "coni",
    DWARF = "mosus"
  },
  ["ROOMY"] = {
    ELF = "api",
    GOBLIN = "dungnoz",
    HUMAN = "kasmi",
    DWARF = "omthel"
  },
  ["ROOT"] = {
    ELF = "nemo",
    GOBLIN = "lobok",
    HUMAN = "tegism",
    DWARF = "odur"
  },
  ["ROSE"] = {
    ELF = "sareve",
    GOBLIN = "umstos",
    HUMAN = "tawki",
    DWARF = "istbar"
  },
  ["ROT"] = {
    ELF = "feware",
    GOBLIN = "nom",
    HUMAN = "suthro",
    DWARF = "zodost"
  },
  ["ROUGH"] = {
    ELF = "otha",
    GOBLIN = "basnung",
    HUMAN = "atlel",
    DWARF = "dumat"
  },
  ["ROYAL"] = {
    ELF = "ariyi",
    GOBLIN = "xasnos",
    HUMAN = "kashmez",
    DWARF = "relon"
  },
  ["RUIN"] = {
    ELF = "sebeca",
    GOBLIN = "ngÃ»tdo",
    HUMAN = "bistra",
    DWARF = "notlith"
  },
  ["RUIN_V"] = {
    ELF = "cafu",
    GOBLIN = "steg",
    HUMAN = "jamak",
    DWARF = "suthÃ¥n"
  },
  ["RULER"] = {
    ELF = "thÃ¨ne",
    GOBLIN = "ongno",
    HUMAN = "kastrol",
    DWARF = "ilid"
  },
  ["RUMOR"] = {
    ELF = "gilafi",
    GOBLIN = "ludosm",
    HUMAN = "imi",
    DWARF = "tithleth"
  },
  ["RUST"] = {
    ELF = "caqua",
    GOBLIN = "snab",
    HUMAN = "atu",
    DWARF = "kezar"
  },
  ["SABRE"] = {
    ELF = "siniti",
    GOBLIN = "sat",
    HUMAN = "vispol",
    DWARF = "ast"
  },
  ["SACK"] = {
    ELF = "fama",
    GOBLIN = "stror",
    HUMAN = "das",
    DWARF = "fath"
  },
  ["SAINT"] = {
    ELF = "elale",
    GOBLIN = "sÃ¥kno",
    HUMAN = "kazis",
    DWARF = "tÃ¶lÃºn"
  },
  ["SALT"] = {
    ELF = "cÃ¨ro",
    GOBLIN = "kosmdasp",
    HUMAN = "oni",
    DWARF = "nabid"
  },
  ["SALVE"] = {
    ELF = "olaca",
    GOBLIN = "spug",
    HUMAN = "bemta",
    DWARF = "sibrek"
  },
  ["SAP"] = {
    ELF = "fimere",
    GOBLIN = "at",
    HUMAN = "ikka",
    DWARF = "thining"
  },
  ["SATIN"] = {
    ELF = "lesana",
    GOBLIN = "ungxa",
    HUMAN = "smenre",
    DWARF = "gasÃ¬s"
  },
  ["SAVAGE"] = {
    ELF = "cirethi",
    GOBLIN = "smoxut",
    HUMAN = "rulac",
    DWARF = "noglesh"
  },
  ["SAVAGERY"] = {
    ELF = "fetho",
    GOBLIN = "zulast",
    HUMAN = "ramstom",
    DWARF = "aroz"
  },
  ["SAVIOR"] = {
    ELF = "mela",
    GOBLIN = "spospo",
    HUMAN = "girus",
    DWARF = "tÃ¢mol"
  },
  ["SCAB"] = {
    ELF = "isalo",
    GOBLIN = "boslut",
    HUMAN = "purog",
    DWARF = "nanul"
  },
  ["SCAR"] = {
    ELF = "wami",
    GOBLIN = "loz",
    HUMAN = "fensast",
    DWARF = "urrÃ¯th"
  },
  ["SCOLD"] = {
    ELF = "thoci",
    GOBLIN = "ura",
    HUMAN = "strepuv",
    DWARF = "kikÃ«s"
  },
  ["SCORPION"] = {
    ELF = "nosaro",
    GOBLIN = "strodno",
    HUMAN = "dothrem",
    DWARF = "askak"
  },
  ["SCRATCH"] = {
    ELF = "timi",
    GOBLIN = "nutxox",
    HUMAN = "tohwot",
    DWARF = "kes"
  },
  ["SCOURGE"] = {
    ELF = "fÃ©tha",
    GOBLIN = "song",
    HUMAN = "etuk",
    DWARF = "abshoth"
  },
  ["SCREAM"] = {
    ELF = "fiweno",
    GOBLIN = "slag",
    HUMAN = "uho",
    DWARF = "ubas"
  },
  ["SCUM"] = {
    ELF = "afetho",
    GOBLIN = "Ã¶g",
    HUMAN = "rustrul",
    DWARF = "angish"
  },
  ["SEA"] = {
    ELF = "lene",
    GOBLIN = "ozob",
    HUMAN = "iÃ±o",
    DWARF = "allas"
  },
  ["SEAL_ANIMAL"] = {
    ELF = "ricote",
    GOBLIN = "uzbad",
    HUMAN = "epo",
    DWARF = "gembish"
  },
  ["SEAL_ART"] = {
    ELF = "athi",
    GOBLIN = "momnux",
    HUMAN = "quenir",
    DWARF = "urvad"
  },
  ["SEAM"] = {
    ELF = "alere",
    GOBLIN = "nomu",
    HUMAN = "bir",
    DWARF = "fel"
  },
  ["SEASON"] = {
    ELF = "ameli",
    GOBLIN = "meslu",
    HUMAN = "ked",
    DWARF = "ingul"
  },
  ["SECRET"] = {
    ELF = "sapi",
    GOBLIN = "smoxspu",
    HUMAN = "bikdÃ¡",
    DWARF = "nekut"
  },
  ["SEDUCE"] = {
    ELF = "lerine",
    GOBLIN = "amxu",
    HUMAN = "lerdi",
    DWARF = "genlath"
  },
  ["SEDUCER"] = {
    ELF = "liÃ¿etha",
    GOBLIN = "asno",
    HUMAN = "masli",
    DWARF = "shulmik"
  },
  ["SEED"] = {
    ELF = "are",
    GOBLIN = "Ã¶smosp",
    HUMAN = "ase",
    DWARF = "lenod"
  },
  ["SEER"] = {
    ELF = "abÃ­mu",
    GOBLIN = "zÃ´nÃ¥",
    HUMAN = "atkil",
    DWARF = "abras"
  },
  ["SEIZE"] = {
    ELF = "litho",
    GOBLIN = "tosnak",
    HUMAN = "muk",
    DWARF = "asol"
  },
  ["SERPENT"] = {
    ELF = "relira",
    GOBLIN = "olsmu",
    HUMAN = "ithrat",
    DWARF = "shethel"
  },
  ["SERVANT"] = {
    ELF = "cavemi",
    GOBLIN = "nguk",
    HUMAN = "smomper",
    DWARF = "urnÃ»t"
  },
  ["SEVER"] = {
    ELF = "sici",
    GOBLIN = "koxstas",
    HUMAN = "koto",
    DWARF = "zursul"
  },
  ["SEWER"] = {
    ELF = "caretha",
    GOBLIN = "oxxo",
    HUMAN = "fubag",
    DWARF = "othsal"
  },
  ["SHADOW"] = {
    ELF = "obi",
    GOBLIN = "akon",
    HUMAN = "osman",
    DWARF = "shedim"
  },
  ["SHAFT"] = {
    ELF = "isa",
    GOBLIN = "Ã¤b",
    HUMAN = "oxut",
    DWARF = "arak"
  },
  ["SHANK"] = {
    ELF = "izÃ©",
    GOBLIN = "uk",
    HUMAN = "epxa",
    DWARF = "tizÃ¶t"
  },
  ["SHARK"] = {
    ELF = "cequova",
    GOBLIN = "slÃ¥ngo",
    HUMAN = "gorhax",
    DWARF = "taran"
  },
  ["SHEAR"] = {
    ELF = "inithi",
    GOBLIN = "rungdo",
    HUMAN = "ika",
    DWARF = "bithit"
  },
  ["SHEEN"] = {
    ELF = "itha",
    GOBLIN = "oko",
    HUMAN = "ibu",
    DWARF = "otik"
  },
  ["SHELL"] = {
    ELF = "caraca",
    GOBLIN = "Ã¥tsnusm",
    HUMAN = "luthi",
    DWARF = "kerlÃ®g"
  },
  ["SHELTER"] = {
    ELF = "fera",
    GOBLIN = "strolu",
    HUMAN = "jasro",
    DWARF = "lÃªned"
  },
  ["SHIELD"] = {
    ELF = "veca",
    GOBLIN = "ulsa",
    HUMAN = "cemir",
    DWARF = "sodel"
  },
  ["SHIMMER"] = {
    ELF = "firi",
    GOBLIN = "lom",
    HUMAN = "ene",
    DWARF = "Ã´nam"
  },
  ["SHIP"] = {
    ELF = "otira",
    GOBLIN = "aste",
    HUMAN = "aril",
    DWARF = "zuglar"
  },
  ["SHOOT"] = {
    ELF = "sesi",
    GOBLIN = "sloxuk",
    HUMAN = "oti",
    DWARF = "keskal"
  },
  ["SHOW"] = {
    ELF = "rara",
    GOBLIN = "stongnub",
    HUMAN = "lershi",
    DWARF = "nÃ¥st"
  },
  ["SHRED"] = {
    ELF = "rilovi",
    GOBLIN = "ogmong",
    HUMAN = "gitoth",
    DWARF = "uvÃ³th"
  },
  ["SHRIEK"] = {
    ELF = "bithili",
    GOBLIN = "ubstusp",
    HUMAN = "rash",
    DWARF = "mÃ®vid"
  },
  ["SHUT"] = {
    ELF = "abo",
    GOBLIN = "esm",
    HUMAN = "epek",
    DWARF = "Ã©th"
  },
  ["SICK"] = {
    ELF = "fethida",
    GOBLIN = "nÃ«b",
    HUMAN = "usmel",
    DWARF = "kafÃ¢sh"
  },
  ["SICKNESS"] = {
    ELF = "macala",
    GOBLIN = "slok",
    HUMAN = "shamsig",
    DWARF = "ngumrash"
  },
  ["SIEGE"] = {
    ELF = "thima",
    GOBLIN = "etosp",
    HUMAN = "rislu",
    DWARF = "zokun"
  },
  ["SILENCE"] = {
    ELF = "inori",
    GOBLIN = "rut",
    HUMAN = "udul",
    DWARF = "eshom"
  },
  ["SILK"] = {
    ELF = "yarare",
    GOBLIN = "egod",
    HUMAN = "sushsath",
    DWARF = "nesteth"
  },
  ["SILKY"] = {
    ELF = "amane",
    GOBLIN = "ogna",
    HUMAN = "desli",
    DWARF = "thebil"
  },
  ["SILT"] = {
    ELF = "rema",
    GOBLIN = "omub",
    HUMAN = "epah",
    DWARF = "ammesh"
  },
  ["SILVER"] = {
    ELF = "nelare",
    GOBLIN = "one",
    HUMAN = "obin",
    DWARF = "ral"
  },
  ["SIN"] = {
    ELF = "vathi",
    GOBLIN = "zolak",
    HUMAN = "githu",
    DWARF = "reksas"
  },
  ["SINEW"] = {
    ELF = "tida",
    GOBLIN = "sloslub",
    HUMAN = "Ã±ed",
    DWARF = "gesis"
  },
  ["SING"] = {
    ELF = "ova",
    GOBLIN = "okum",
    HUMAN = "thruni",
    DWARF = "osal"
  },
  ["SISTER"] = {
    ELF = "betha",
    GOBLIN = "bÃ«xo",
    HUMAN = "lani",
    DWARF = "anir"
  },
  ["SKIRT_CLOTHING"] = {
    ELF = "ecafe",
    GOBLIN = "ar",
    HUMAN = "beksur",
    DWARF = "nabreth"
  },
  ["SKIRT_VERB"] = {
    ELF = "thecere",
    GOBLIN = "ukong",
    HUMAN = "apa",
    DWARF = "dakÃ¤l"
  },
  ["SKUNK"] = {
    ELF = "dipane",
    GOBLIN = "masnÃ¤m",
    HUMAN = "slenshi",
    DWARF = "rungak"
  },
  ["SKULL"] = {
    ELF = "ome",
    GOBLIN = "unu",
    HUMAN = "sath",
    DWARF = "nekol"
  },
  ["SKY"] = {
    ELF = "eliye",
    GOBLIN = "oslak",
    HUMAN = "cilko",
    DWARF = "anriz"
  },
  ["SLAUGHTER"] = {
    ELF = "roresa",
    GOBLIN = "arspun",
    HUMAN = "rosmic",
    DWARF = "kosh"
  },
  ["SLAVE"] = {
    ELF = "urepe",
    GOBLIN = "smanges",
    HUMAN = "cubnor",
    DWARF = "noth"
  },
  ["SLAYER"] = {
    ELF = "mÃ¨cÃ¬re",
    GOBLIN = "stuzÃ¶g",
    HUMAN = "rongquan",
    DWARF = "tharnas"
  },
  ["SLIM"] = {
    ELF = "anesa",
    GOBLIN = "mubo",
    HUMAN = "enas",
    DWARF = "gansit"
  },
  ["SLIME"] = {
    ELF = "quathe",
    GOBLIN = "slesnan",
    HUMAN = "voled",
    DWARF = "bÃ goz"
  },
  ["SLING"] = {
    ELF = "amate",
    GOBLIN = "ugÃ«",
    HUMAN = "ivak",
    DWARF = "bim"
  },
  ["SLINK"] = {
    ELF = "ilethe",
    GOBLIN = "nadog",
    HUMAN = "sothi",
    DWARF = "themthir"
  },
  ["SLIT"] = {
    ELF = "Ã¬fi",
    GOBLIN = "xud",
    HUMAN = "kehe",
    DWARF = "sakil"
  },
  ["SLITHER"] = {
    ELF = "mifali",
    GOBLIN = "sangnosm",
    HUMAN = "ostra",
    DWARF = "tekmok"
  },
  ["SLIVER"] = {
    ELF = "rili",
    GOBLIN = "uz",
    HUMAN = "Ã¡piv",
    DWARF = "rasuk"
  },
  ["SLOTH"] = {
    ELF = "timeba",
    GOBLIN = "ongo",
    HUMAN = "thruque",
    DWARF = "gÃ¤zot"
  },
  ["SLUG"] = {
    ELF = "ralu",
    GOBLIN = "omu",
    HUMAN = "dush",
    DWARF = "tozÃ¶r"
  },
  ["SMASH"] = {
    ELF = "eremo",
    GOBLIN = "uzest",
    HUMAN = "athroc",
    DWARF = "tob"
  },
  ["SMILE"] = {
    ELF = "lali",
    GOBLIN = "uspuk",
    HUMAN = "caÃ±i",
    DWARF = "kal"
  },
  ["SMITH"] = {
    ELF = "macame",
    GOBLIN = "am",
    HUMAN = "semod",
    DWARF = "eshtÃ¢n"
  },
  ["SMOKE"] = {
    ELF = "thafa",
    GOBLIN = "uspsast",
    HUMAN = "ipan",
    DWARF = "mezum"
  },
  ["SMOOTH"] = {
    ELF = "tane",
    GOBLIN = "spugkad",
    HUMAN = "unbeh",
    DWARF = "umar"
  },
  ["SMOULDER"] = {
    ELF = "caÃ§e",
    GOBLIN = "xubu",
    HUMAN = "eblow",
    DWARF = "zeber"
  },
  ["SNACK"] = {
    ELF = "selera",
    GOBLIN = "gud",
    HUMAN = "sizet",
    DWARF = "geles"
  },
  ["SNAKE"] = {
    ELF = "imaza",
    GOBLIN = "slorust",
    HUMAN = "rosha",
    DWARF = "therleth"
  },
  ["SNEER"] = {
    ELF = "ifada",
    GOBLIN = "ostrur",
    HUMAN = "stimze",
    DWARF = "tinan"
  },
  ["SNOT"] = {
    ELF = "esaga",
    GOBLIN = "kosmzÃ¥",
    HUMAN = "quula",
    DWARF = "zekrim"
  },
  ["SNUGGLE"] = {
    ELF = "meleye",
    GOBLIN = "smum",
    HUMAN = "woru",
    DWARF = "magel"
  },
  ["SOIL"] = {
    ELF = "avi",
    GOBLIN = "snustrok",
    HUMAN = "ocul",
    DWARF = "adur"
  },
  ["SOLDIER"] = {
    ELF = "ethare",
    GOBLIN = "oxo",
    HUMAN = "tath",
    DWARF = "ezar"
  },
  ["SOOT"] = {
    ELF = "sÃ¬va",
    GOBLIN = "aton",
    HUMAN = "ultho",
    DWARF = "bonun"
  },
  ["SOOTHE"] = {
    ELF = "lawa",
    GOBLIN = "ormo",
    HUMAN = "gelom",
    DWARF = "bÃ»nem"
  },
  ["SORROW"] = {
    ELF = "nathi",
    GOBLIN = "Ã¥kru",
    HUMAN = "nul",
    DWARF = "egur"
  },
  ["SOUL"] = {
    ELF = "mare",
    GOBLIN = "udÃ¶",
    HUMAN = "atho",
    DWARF = "unol"
  },
  ["SOUND"] = {
    ELF = "caÃ¿a",
    GOBLIN = "ngoslun",
    HUMAN = "lide",
    DWARF = "vod"
  },
  ["SOUTH"] = {
    ELF = "liri",
    GOBLIN = "zuslust",
    HUMAN = "darok",
    DWARF = "lal"
  },
  ["SPASM"] = {
    ELF = "erawi",
    GOBLIN = "bodod",
    HUMAN = "tilesh",
    DWARF = "debish"
  },
  ["SPAWN"] = {
    ELF = "recile",
    GOBLIN = "smÃ´nge",
    HUMAN = "throsh",
    DWARF = "bushos"
  },
  ["SPEAR"] = {
    ELF = "iti",
    GOBLIN = "bukza",
    HUMAN = "asi",
    DWARF = "lokum"
  },
  ["SPELL"] = {
    ELF = "seneri",
    GOBLIN = "spespo",
    HUMAN = "reloth",
    DWARF = "thortith"
  },
  ["SPICE"] = {
    ELF = "thithi",
    GOBLIN = "tux",
    HUMAN = "sheÃ±e",
    DWARF = "omÃ¢t"
  },
  ["SPIDER"] = {
    ELF = "thepani",
    GOBLIN = "utes",
    HUMAN = "azoc",
    DWARF = "sethal"
  },
  ["SPIDERY"] = {
    ELF = "terathi",
    GOBLIN = "osmÃ¶sp",
    HUMAN = "oshgeth",
    DWARF = "soshor"
  },
  ["SPIKE"] = {
    ELF = "eyÃ¬",
    GOBLIN = "gugol",
    HUMAN = "umil",
    DWARF = "thocit"
  },
  ["SPIN"] = {
    ELF = "thitha",
    GOBLIN = "osput",
    HUMAN = "famo",
    DWARF = "esesh"
  },
  ["SPINE"] = {
    ELF = "micaca",
    GOBLIN = "slesat",
    HUMAN = "artha",
    DWARF = "lÃ»rit"
  },
  ["SPIRIT"] = {
    ELF = "ano",
    GOBLIN = "stusnu",
    HUMAN = "omud",
    DWARF = "ubal"
  },
  ["SPIT"] = {
    ELF = "fefu",
    GOBLIN = "gusmul",
    HUMAN = "smemak",
    DWARF = "Ã²stob"
  },
  ["SPITTLE"] = {
    ELF = "belepi",
    GOBLIN = "stospdab",
    HUMAN = "uquud",
    DWARF = "lashid"
  },
  ["SPOIL"] = {
    ELF = "nimife",
    GOBLIN = "bur",
    HUMAN = "vuca",
    DWARF = "usur"
  },
  ["SPOON"] = {
    ELF = "theni",
    GOBLIN = "somug",
    HUMAN = "tamed",
    DWARF = "kob"
  },
  ["SPRING_NOUN"] = {
    ELF = "Ã¿elawe",
    GOBLIN = "xestor",
    HUMAN = "tolis",
    DWARF = "kigok"
  },
  ["SPRING_SEASON"] = {
    ELF = "amena",
    GOBLIN = "gaspa",
    HUMAN = "bisan",
    DWARF = "bekom"
  },
  ["SPRING_VERB"] = {
    ELF = "inere",
    GOBLIN = "non",
    HUMAN = "pude",
    DWARF = "magak"
  },
  ["SPRY"] = {
    ELF = "awiyi",
    GOBLIN = "slulo",
    HUMAN = "iqui",
    DWARF = "vÃ«s"
  },
  ["SPY"] = {
    ELF = "namova",
    GOBLIN = "espe",
    HUMAN = "ustol",
    DWARF = "estrith"
  },
  ["SQUID"] = {
    ELF = "nethitha",
    GOBLIN = "ozstag",
    HUMAN = "galel",
    DWARF = "gongith"
  },
  ["SQUIRM"] = {
    ELF = "Ã©tha",
    GOBLIN = "xunggob",
    HUMAN = "quefo",
    DWARF = "dugud"
  },
  ["STAB"] = {
    ELF = "ridi",
    GOBLIN = "gostus",
    HUMAN = "vope",
    DWARF = "zat"
  },
  ["STAFF"] = {
    ELF = "sila",
    GOBLIN = "ukod",
    HUMAN = "ebdi",
    DWARF = "nomal"
  },
  ["STALK"] = {
    ELF = "nala",
    GOBLIN = "astol",
    HUMAN = "kod",
    DWARF = "oltud"
  },
  ["STAND"] = {
    ELF = "rino",
    GOBLIN = "axod",
    HUMAN = "wur",
    DWARF = "savot"
  },
  ["STAR"] = {
    ELF = "ila",
    GOBLIN = "ex",
    HUMAN = "ama",
    DWARF = "vÃ®r"
  },
  ["STEED"] = {
    ELF = "irumo",
    GOBLIN = "ngustut",
    HUMAN = "iÃ±u",
    DWARF = "dustÃ®k"
  },
  ["STARVE"] = {
    ELF = "theva",
    GOBLIN = "okal",
    HUMAN = "loslal",
    DWARF = "shÃ¬stsak"
  },
  ["STEAL"] = {
    ELF = "tafizÃ¨",
    GOBLIN = "uksos",
    HUMAN = "icev",
    DWARF = "risid"
  },
  ["STEEL"] = {
    ELF = "inire",
    GOBLIN = "zodsto",
    HUMAN = "kadest",
    DWARF = "deler"
  },
  ["STENCH"] = {
    ELF = "nithami",
    GOBLIN = "osnusm",
    HUMAN = "nagnod",
    DWARF = "aztong"
  },
  ["STERN"] = {
    ELF = "thani",
    GOBLIN = "tuxÃ»g",
    HUMAN = "rug",
    DWARF = "gÃ¯non"
  },
  ["STICK_WOOD"] = {
    ELF = "sanetha",
    GOBLIN = "xortu",
    HUMAN = "oqui",
    DWARF = "sholil"
  },
  ["STICK_VERB"] = {
    ELF = "ithÃ³",
    GOBLIN = "ulo",
    HUMAN = "sipkat",
    DWARF = "ecut"
  },
  ["STICKY"] = {
    ELF = "mebithi",
    GOBLIN = "zutÃ´",
    HUMAN = "thrumok",
    DWARF = "mÃ«tin"
  },
  ["STONE"] = {
    ELF = "queca",
    GOBLIN = "ngomstu",
    HUMAN = "ado",
    DWARF = "lam"
  },
  ["STORM"] = {
    ELF = "vinena",
    GOBLIN = "ozo",
    HUMAN = "issha",
    DWARF = "togal"
  },
  ["STRANGE"] = {
    ELF = "amomu",
    GOBLIN = "gut",
    HUMAN = "mumot",
    DWARF = "mot"
  },
  ["STRAP"] = {
    ELF = "fepa",
    GOBLIN = "ustÃ¥",
    HUMAN = "ini",
    DWARF = "nÃ®les"
  },
  ["STRAPPING_ADJ"] = {
    ELF = "cale",
    GOBLIN = "obstu",
    HUMAN = "cebe",
    DWARF = "nefast"
  },
  ["STRAW"] = {
    ELF = "aÃ¿ife",
    GOBLIN = "slatspu",
    HUMAN = "pak",
    DWARF = "atith"
  },
  ["STRAY"] = {
    ELF = "Ã¨le",
    GOBLIN = "sux",
    HUMAN = "ido",
    DWARF = "rÃªg"
  },
  ["STRENGTH"] = {
    ELF = "ecanÃ³",
    GOBLIN = "sokrÃ¶x",
    HUMAN = "birod",
    DWARF = "emen"
  },
  ["STRETCH"] = {
    ELF = "fithithe",
    GOBLIN = "osmum",
    HUMAN = "epru",
    DWARF = "Ã¤kig"
  },
  ["STRIKE"] = {
    ELF = "liwa",
    GOBLIN = "sangÃ¶sm",
    HUMAN = "casot",
    DWARF = "abod"
  },
  ["STROKE"] = {
    ELF = "lelu",
    GOBLIN = "smumu",
    HUMAN = "adi",
    DWARF = "sat"
  },
  ["STUNT"] = {
    ELF = "cuwiwe",
    GOBLIN = "Ã¶lku",
    HUMAN = "banspo",
    DWARF = "timad"
  },
  ["STUNTED"] = {
    ELF = "cecica",
    GOBLIN = "ed",
    HUMAN = "punet",
    DWARF = "ibas"
  },
  ["STUPID"] = {
    ELF = "bifi",
    GOBLIN = "Ã¶sna",
    HUMAN = "Ã¡pbac",
    DWARF = "othob"
  },
  ["STUTTER"] = {
    ELF = "afibi",
    GOBLIN = "sebo",
    HUMAN = "thrithur",
    DWARF = "fÃ»beg"
  },
  ["STYLE"] = {
    ELF = "kifino",
    GOBLIN = "ustgast",
    HUMAN = "gicast",
    DWARF = "tunur"
  },
  ["SUBORDINATE"] = {
    ELF = "ecani",
    GOBLIN = "lon",
    HUMAN = "med",
    DWARF = "idgag"
  },
  ["SUCK"] = {
    ELF = "pelese",
    GOBLIN = "oson",
    HUMAN = "engo",
    DWARF = "eb"
  },
  ["SUFFERING"] = {
    ELF = "necimi",
    GOBLIN = "usmraz",
    HUMAN = "pogush",
    DWARF = "omshit"
  },
  ["SUGAR"] = {
    ELF = "fili",
    GOBLIN = "langom",
    HUMAN = "duka",
    DWARF = "ibes"
  },
  ["SULLY"] = {
    ELF = "Ã­rede",
    GOBLIN = "ungust",
    HUMAN = "thacsum",
    DWARF = "oceg"
  },
  ["SULLEN"] = {
    ELF = "ciquo",
    GOBLIN = "esme",
    HUMAN = "ong",
    DWARF = "akuth"
  },
  ["SUMMER"] = {
    ELF = "imara",
    GOBLIN = "Ã´ng",
    HUMAN = "anthil",
    DWARF = "isram"
  },
  ["SUN"] = {
    ELF = "amiÃ¿a",
    GOBLIN = "xogak",
    HUMAN = "sÃ¡thra",
    DWARF = "ad"
  },
  ["SUNDER"] = {
    ELF = "rezici",
    GOBLIN = "ozspu",
    HUMAN = "slun",
    DWARF = "imgoz"
  },
  ["SUPPER"] = {
    ELF = "enani",
    GOBLIN = "arad",
    HUMAN = "est",
    DWARF = "nis"
  },
  ["SURPRISE"] = {
    ELF = "ilicÃ¨",
    GOBLIN = "bunok",
    HUMAN = "lastret",
    DWARF = "stot"
  },
  ["SWAMP"] = {
    ELF = "calovi",
    GOBLIN = "slexsmul",
    HUMAN = "monal",
    DWARF = "Ã¶gred"
  },
  ["SWEAT"] = {
    ELF = "thelo",
    GOBLIN = "uxu",
    HUMAN = "gabe",
    DWARF = "sined"
  },
  ["SWEET"] = {
    ELF = "tira",
    GOBLIN = "xospo",
    HUMAN = "ciko",
    DWARF = "tecÃ k"
  },
  ["SWIFT"] = {
    ELF = "ilire",
    GOBLIN = "xungbu",
    HUMAN = "kose",
    DWARF = "subet"
  },
  ["SWIM"] = {
    ELF = "enolo",
    GOBLIN = "ato",
    HUMAN = "laslem",
    DWARF = "urmim"
  },
  ["SWINE"] = {
    ELF = "omala",
    GOBLIN = "rudslas",
    HUMAN = "budaw",
    DWARF = "obash"
  },
  ["SWORD"] = {
    ELF = "ocade",
    GOBLIN = "oxox",
    HUMAN = "thil",
    DWARF = "dastot"
  },
  ["SYRUP"] = {
    ELF = "aru",
    GOBLIN = "gok",
    HUMAN = "heju",
    DWARF = "udib"
  },
  ["TAKER"] = {
    ELF = "nafi",
    GOBLIN = "xok",
    HUMAN = "lenge",
    DWARF = "enkos"
  },
  ["TAIL"] = {
    ELF = "yawo",
    GOBLIN = "ostusm",
    HUMAN = "duto",
    DWARF = "kesh"
  },
  ["TALON"] = {
    ELF = "cata",
    GOBLIN = "ngedlu",
    HUMAN = "teshil",
    DWARF = "kidet"
  },
  ["TAR"] = {
    ELF = "Ã¹mapi",
    GOBLIN = "zorad",
    HUMAN = "ustom",
    DWARF = "ob"
  },
  ["TARNISH"] = {
    ELF = "malabu",
    GOBLIN = "Ãªbung",
    HUMAN = "rusus",
    DWARF = "thilsÃ©g"
  },
  ["TELL"] = {
    ELF = "sÃ©le",
    GOBLIN = "osnol",
    HUMAN = "arli",
    DWARF = "asteb"
  },
  ["TEMPEST"] = {
    ELF = "rayali",
    GOBLIN = "ebno",
    HUMAN = "artuk",
    DWARF = "akmesh"
  },
  ["TEAR"] = {
    ELF = "mirise",
    GOBLIN = "moslÃ«x",
    HUMAN = "madum",
    DWARF = "vim"
  },
  ["TERROR"] = {
    ELF = "asithi",
    GOBLIN = "nguslu",
    HUMAN = "ost",
    DWARF = "angzak"
  },
  ["THIEF"] = {
    ELF = "urithi",
    GOBLIN = "snang",
    HUMAN = "sewat",
    DWARF = "gakit"
  },
  ["THIRST"] = {
    ELF = "pacata",
    GOBLIN = "strabtom",
    HUMAN = "ethgath",
    DWARF = "rÃ«cus"
  },
  ["THORN"] = {
    ELF = "iki",
    GOBLIN = "spuspo",
    HUMAN = "pik",
    DWARF = "kurik"
  },
  ["THRALL"] = {
    ELF = "nenu",
    GOBLIN = "snuslok",
    HUMAN = "ganra",
    DWARF = "unkÃ­l"
  },
  ["THREE"] = {
    ELF = "sara",
    GOBLIN = "rugol",
    HUMAN = "akku",
    DWARF = "mez"
  },
  ["THROAT"] = {
    ELF = "cinili",
    GOBLIN = "gaspgud",
    HUMAN = "kosha",
    DWARF = "erith"
  },
  ["THRONE"] = {
    ELF = "toneri",
    GOBLIN = "zongosp",
    HUMAN = "sathrel",
    DWARF = "kalur"
  },
  ["THROWER"] = {
    ELF = "ireci",
    GOBLIN = "slobu",
    HUMAN = "kom",
    DWARF = "arros"
  },
  ["THUNDER"] = {
    ELF = "eletha",
    GOBLIN = "nust",
    HUMAN = "turot",
    DWARF = "amud"
  },
  ["TICK_ANIMAL"] = {
    ELF = "pamÃ¨ne",
    GOBLIN = "stÃ¢sost",
    HUMAN = "slushu",
    DWARF = "nobgost"
  },
  ["TICK_CLOCK"] = {
    ELF = "wele",
    GOBLIN = "gug",
    HUMAN = "puc",
    DWARF = "tan"
  },
  ["TIGHT"] = {
    ELF = "febe",
    GOBLIN = "gutu",
    HUMAN = "ithros",
    DWARF = "lÃ¯d"
  },
  ["TIME"] = {
    ELF = "nela",
    GOBLIN = "aspsa",
    HUMAN = "atir",
    DWARF = "ashok"
  },
  ["TOAD"] = {
    ELF = "imadu",
    GOBLIN = "ngusnog",
    HUMAN = "budok",
    DWARF = "nod"
  },
  ["TOE"] = {
    ELF = "nani",
    GOBLIN = "osmnog",
    HUMAN = "domi",
    DWARF = "nin"
  },
  ["TOMB"] = {
    ELF = "nelara",
    GOBLIN = "zakosp",
    HUMAN = "lomoth",
    DWARF = "rakust"
  },
  ["TOME"] = {
    ELF = "emora",
    GOBLIN = "bossu",
    HUMAN = "nithim",
    DWARF = "melbil"
  },
  ["TONGUE"] = {
    ELF = "alotha",
    GOBLIN = "asnam",
    HUMAN = "ote",
    DWARF = "nol"
  },
  ["TOOTH"] = {
    ELF = "vare",
    GOBLIN = "tad",
    HUMAN = "nocam",
    DWARF = "raz"
  },
  ["TORMENT"] = {
    ELF = "melici",
    GOBLIN = "nako",
    HUMAN = "kushet",
    DWARF = "dostust"
  },
  ["TOUCH"] = {
    ELF = "mave",
    GOBLIN = "sledÃ¥s",
    HUMAN = "dema",
    DWARF = "tat"
  },
  ["TOUCHY"] = {
    ELF = "fucali",
    GOBLIN = "tet",
    HUMAN = "moncu",
    DWARF = "stÃ¯vut"
  },
  ["TOUR"] = {
    ELF = "rima",
    GOBLIN = "otuk",
    HUMAN = "tal",
    DWARF = "sigun"
  },
  ["TOWER"] = {
    ELF = "atheli",
    GOBLIN = "spÃ¶stro",
    HUMAN = "ono",
    DWARF = "urdim"
  },
  ["TRAIL"] = {
    ELF = "lanale",
    GOBLIN = "olgost",
    HUMAN = "fanu",
    DWARF = "kÃ¤lÃ¡n"
  },
  ["TRANCE"] = {
    ELF = "omina",
    GOBLIN = "stangdo",
    HUMAN = "tuco",
    DWARF = "shelret"
  },
  ["TRAP"] = {
    ELF = "abola",
    GOBLIN = "stoslo",
    HUMAN = "losric",
    DWARF = "Ã¯ggal"
  },
  ["TRASH"] = {
    ELF = "repefe",
    GOBLIN = "toslug",
    HUMAN = "othra",
    DWARF = "rÃ«dreg"
  },
  ["TREASURE"] = {
    ELF = "beraÃ¿i",
    GOBLIN = "osna",
    HUMAN = "mistrum",
    DWARF = "idrÃ¤th"
  },
  ["TREAT"] = {
    ELF = "ini",
    GOBLIN = "zastuz",
    HUMAN = "giki",
    DWARF = "datlad"
  },
  ["TREATY"] = {
    ELF = "liriva",
    GOBLIN = "xuststu",
    HUMAN = "threbe",
    DWARF = "ilral"
  },
  ["TRENCH"] = {
    ELF = "wÃ¨weya",
    GOBLIN = "ngustrang",
    HUMAN = "rel",
    DWARF = "borik"
  },
  ["TRIBE"] = {
    ELF = "emene",
    GOBLIN = "sesnum",
    HUMAN = "alho",
    DWARF = "meden"
  },
  ["TRICK"] = {
    ELF = "merame",
    GOBLIN = "adsta",
    HUMAN = "engdul",
    DWARF = "vafig"
  },
  ["TRICKERY"] = {
    ELF = "wawana",
    GOBLIN = "ozzeb",
    HUMAN = "mestri",
    DWARF = "tÃ­zen"
  },
  ["TRIM"] = {
    ELF = "rene",
    GOBLIN = "oro",
    HUMAN = "ocda",
    DWARF = "dizesh"
  },
  ["TROUBLE"] = {
    ELF = "raliwo",
    GOBLIN = "osnon",
    HUMAN = "bÃ¡sko",
    DWARF = "kobem"
  },
  ["TUG"] = {
    ELF = "ifa",
    GOBLIN = "ursnag",
    HUMAN = "inin",
    DWARF = "cavor"
  },
  ["TULIP"] = {
    ELF = "enina",
    GOBLIN = "tusm",
    HUMAN = "lasiv",
    DWARF = "shilrÃ r"
  },
  ["TUMBLE"] = {
    ELF = "carethe",
    GOBLIN = "asmon",
    HUMAN = "slanÃ¡",
    DWARF = "segun"
  },
  ["TUMOR"] = {
    ELF = "niÃ¿eru",
    GOBLIN = "smesp",
    HUMAN = "ongul",
    DWARF = "messog"
  },
  ["TURMOIL"] = {
    ELF = "bedotha",
    GOBLIN = "moslol",
    HUMAN = "imthor",
    DWARF = "bukith"
  },
  ["TUSK"] = {
    ELF = "iferi",
    GOBLIN = "lurngu",
    HUMAN = "icar",
    DWARF = "bufut"
  },
  ["TWEET"] = {
    ELF = "pipe",
    GOBLIN = "oxung",
    HUMAN = "esti",
    DWARF = "nilim"
  },
  ["TWILIGHT"] = {
    ELF = "nawara",
    GOBLIN = "zomus",
    HUMAN = "bekor",
    DWARF = "ingtak"
  },
  ["TWINE"] = {
    ELF = "withe",
    GOBLIN = "bÃ¤stza",
    HUMAN = "atthem",
    DWARF = "damor"
  },
  ["TWIST"] = {
    ELF = "relÃ¨pi",
    GOBLIN = "xost",
    HUMAN = "tokri",
    DWARF = "gim"
  },
  ["TWO"] = {
    ELF = "teme",
    GOBLIN = "stazgud",
    HUMAN = "lad",
    DWARF = "nob"
  },
  ["UGLY"] = {
    ELF = "nÃ¹madu",
    GOBLIN = "uzob",
    HUMAN = "setnu",
    DWARF = "eknar"
  },
  ["ULCER"] = {
    ELF = "calethe",
    GOBLIN = "spadngo",
    HUMAN = "focon",
    DWARF = "mengib"
  },
  ["ULTIMATE"] = {
    ELF = "eno",
    GOBLIN = "ungsma",
    HUMAN = "anar",
    DWARF = "isrir"
  },
  ["ULTRA"] = {
    ELF = "irani",
    GOBLIN = "altÃ¶g",
    HUMAN = "ishra",
    DWARF = "ishÃ«m"
  },
  ["UNBRIDLED"] = {
    ELF = "ayafa",
    GOBLIN = "bongu",
    HUMAN = "uque",
    DWARF = "ticek"
  },
  ["UNCLE"] = {
    ELF = "ibi",
    GOBLIN = "ngudem",
    HUMAN = "mokun",
    DWARF = "mer"
  },
  ["UNGODLY"] = {
    ELF = "thanetha",
    GOBLIN = "sum",
    HUMAN = "marcest",
    DWARF = "othÃ¢sh"
  },
  ["UNHOLY"] = {
    ELF = "nabethe",
    GOBLIN = "kuga",
    HUMAN = "seng",
    DWARF = "kÃ´kdath"
  },
  ["UNKEMPT"] = {
    ELF = "ethaci",
    GOBLIN = "ngogosm",
    HUMAN = "jekash",
    DWARF = "distat"
  },
  ["UNSEEN"] = {
    ELF = "neÃ¿e",
    GOBLIN = "uxdu",
    HUMAN = "ehrath",
    DWARF = "nirur"
  },
  ["UNTOWARD"] = {
    ELF = "laseca",
    GOBLIN = "bamngu",
    HUMAN = "gucem",
    DWARF = "kiret"
  },
  ["UNWELCOME"] = {
    ELF = "yÃ¬calÃ©",
    GOBLIN = "obo",
    HUMAN = "toxuth",
    DWARF = "thisrid"
  },
  ["URN"] = {
    ELF = "rupola",
    GOBLIN = "egngun",
    HUMAN = "uja",
    DWARF = "vucar"
  },
  ["USELESS"] = {
    ELF = "liva",
    GOBLIN = "aslÃ«",
    HUMAN = "ngangal",
    DWARF = "kizab"
  },
  ["VANDAL"] = {
    ELF = "irÃ³ci",
    GOBLIN = "Ã«b",
    HUMAN = "acak",
    DWARF = "tudrug"
  },
  ["VEGETABLE"] = {
    ELF = "ine",
    GOBLIN = "malar",
    HUMAN = "losmo",
    DWARF = "sÃªgam"
  },
  ["VEGETATE"] = {
    ELF = "Ã¨nira",
    GOBLIN = "ngusat",
    HUMAN = "fod",
    DWARF = "amluth"
  },
  ["VEGETATION"] = {
    ELF = "inale",
    GOBLIN = "sostux",
    HUMAN = "lucmen",
    DWARF = "nozush"
  },
  ["VELVET"] = {
    ELF = "penopu",
    GOBLIN = "rÃ»xu",
    HUMAN = "gostrim",
    DWARF = "mirstal"
  },
  ["VENOM"] = {
    ELF = "neleni",
    GOBLIN = "luskon",
    HUMAN = "Ã¡mtoc",
    DWARF = "zamoth"
  },
  ["VERMIN"] = {
    ELF = "nirica",
    GOBLIN = "otod",
    HUMAN = "strilu",
    DWARF = "bomik"
  },
  ["VILE"] = {
    ELF = "rÃºfa",
    GOBLIN = "omosp",
    HUMAN = "pod",
    DWARF = "munsog"
  },
  ["VIOLATOR"] = {
    ELF = "thatero",
    GOBLIN = "kozzo",
    HUMAN = "tarusp",
    DWARF = "razmer"
  },
  ["VIOLENCE"] = {
    ELF = "pÃ³borÃ³",
    GOBLIN = "ado",
    HUMAN = "gust",
    DWARF = "liruk"
  },
  ["VIOLET"] = {
    ELF = "mira",
    GOBLIN = "gox",
    HUMAN = "risli",
    DWARF = "geget"
  },
  ["VIPER"] = {
    ELF = "lefari",
    GOBLIN = "rengzu",
    HUMAN = "fathri",
    DWARF = "zenon"
  },
  ["VOICE"] = {
    ELF = "lÃ©na",
    GOBLIN = "dod",
    HUMAN = "perad",
    DWARF = "okol"
  },
  ["VOID"] = {
    ELF = "ava",
    GOBLIN = "ngosto",
    HUMAN = "ung",
    DWARF = "torir"
  },
  ["VOLCANO"] = {
    ELF = "amoya",
    GOBLIN = "uru",
    HUMAN = "amak",
    DWARF = "stodir"
  },
  ["VOMIT"] = {
    ELF = "cemato",
    GOBLIN = "strastnas",
    HUMAN = "sethbap",
    DWARF = "Ã´ggon"
  },
  ["VULTURE"] = {
    ELF = "rathÃ³na",
    GOBLIN = "uzun",
    HUMAN = "Ã¡spast",
    DWARF = "tikis"
  },
  ["WAIL"] = {
    ELF = "omela",
    GOBLIN = "ngonos",
    HUMAN = "tubu",
    DWARF = "unos"
  },
  ["WANDER"] = {
    ELF = "taveve",
    GOBLIN = "snus",
    HUMAN = "lico",
    DWARF = "legon"
  },
  ["WAR"] = {
    ELF = "athama",
    GOBLIN = "aslez",
    HUMAN = "ashro",
    DWARF = "alnis"
  },
  ["WARRIOR"] = {
    ELF = "ese",
    GOBLIN = "slod",
    HUMAN = "strildo",
    DWARF = "Ã¯kor"
  },
  ["WASP"] = {
    ELF = "avafi",
    GOBLIN = "Ã´nu",
    HUMAN = "gadoc",
    DWARF = "tathtak"
  },
  ["WASTE"] = {
    ELF = "tholatho",
    GOBLIN = "dÃªsmo",
    HUMAN = "tob",
    DWARF = "lidod"
  },
  ["WATCH"] = {
    ELF = "casatha",
    GOBLIN = "suru",
    HUMAN = "kiwan",
    DWARF = "azin"
  },
  ["WATCHFUL"] = {
    ELF = "aletha",
    GOBLIN = "ngustrÃ«k",
    HUMAN = "staddat",
    DWARF = "isden"
  },
  ["WAVE"] = {
    ELF = "iru",
    GOBLIN = "ustxu",
    HUMAN = "irum",
    DWARF = "uker"
  },
  ["WAVY"] = {
    ELF = "rerela",
    GOBLIN = "usnob",
    HUMAN = "gorpu",
    DWARF = "kussad"
  },
  ["WEAR"] = {
    ELF = "ribe",
    GOBLIN = "kasprax",
    HUMAN = "damar",
    DWARF = "nilun"
  },
  ["WEASEL"] = {
    ELF = "lethina",
    GOBLIN = "balu",
    HUMAN = "lussum",
    DWARF = "bamgÃ»s"
  },
  ["WEAVER"] = {
    ELF = "namamo",
    GOBLIN = "utsmÃ¢",
    HUMAN = "galir",
    DWARF = "adril"
  },
  ["WEED"] = {
    ELF = "mibi",
    GOBLIN = "spÃ¥lu",
    HUMAN = "thish",
    DWARF = "koshmot"
  },
  ["WEIGHT"] = {
    ELF = "eba",
    GOBLIN = "deslo",
    HUMAN = "ketas",
    DWARF = "Ã¢l"
  },
  ["WEIRD"] = {
    ELF = "yemila",
    GOBLIN = "slosmrez",
    HUMAN = "zemri",
    DWARF = "umgush"
  },
  ["WERE"] = {
    ELF = "rivi",
    GOBLIN = "bem",
    HUMAN = "hixur",
    DWARF = "senel"
  },
  ["WEST"] = {
    ELF = "amÃºra",
    GOBLIN = "obslon",
    HUMAN = "sturos",
    DWARF = "sital"
  },
  ["WHEAT"] = {
    ELF = "yafa",
    GOBLIN = "snasm",
    HUMAN = "athra",
    DWARF = "kil"
  },
  ["WHEEL"] = {
    ELF = "rere",
    GOBLIN = "sost",
    HUMAN = "pobe",
    DWARF = "kol"
  },
  ["WHIP"] = {
    ELF = "baci",
    GOBLIN = "sox",
    HUMAN = "uthret",
    DWARF = "bomrek"
  },
  ["WHISK"] = {
    ELF = "Ã³Ã§a",
    GOBLIN = "smosuk",
    HUMAN = "tuc",
    DWARF = "boket"
  },
  ["WHISKY"] = {
    ELF = "nathaci",
    GOBLIN = "mÃ¥ststu",
    HUMAN = "Ã¡spka",
    DWARF = "atil"
  },
  ["WHISPER"] = {
    ELF = "ayÃ­ti",
    GOBLIN = "ugsnor",
    HUMAN = "ithbi",
    DWARF = "iklist"
  },
  ["WHITE"] = {
    ELF = "alire",
    GOBLIN = "uslun",
    HUMAN = "mela",
    DWARF = "volal"
  },
  ["WICKED"] = {
    ELF = "rithesa",
    GOBLIN = "ngerxung",
    HUMAN = "koru",
    DWARF = "lish"
  },
  ["WILD"] = {
    ELF = "theÃ¿ise",
    GOBLIN = "muso",
    HUMAN = "kozi",
    DWARF = "omrist"
  },
  ["WILL"] = {
    ELF = "cera",
    GOBLIN = "udu",
    HUMAN = "mata",
    DWARF = "ud"
  },
  ["WING"] = {
    ELF = "nine",
    GOBLIN = "bustusm",
    HUMAN = "emtha",
    DWARF = "fesh"
  },
  ["WINTER"] = {
    ELF = "olova",
    GOBLIN = "ostub",
    HUMAN = "niwir",
    DWARF = "akath"
  },
  ["WISP"] = {
    ELF = "ririli",
    GOBLIN = "xor",
    HUMAN = "ulet",
    DWARF = "lim"
  },
  ["WITCH"] = {
    ELF = "lanami",
    GOBLIN = "osta",
    HUMAN = "lural",
    DWARF = "damÃ®d"
  },
  ["WONDER_NOUN"] = {
    ELF = "adela",
    GOBLIN = "bagsnub",
    HUMAN = "ashi",
    DWARF = "anur"
  },
  ["WONDER_VERB"] = {
    ELF = "ibena",
    GOBLIN = "xomu",
    HUMAN = "cathi",
    DWARF = "kulal"
  },
  ["WOOD"] = {
    ELF = "ave",
    GOBLIN = "dÃ´r",
    HUMAN = "pado",
    DWARF = "lolum"
  },
  ["WORK"] = {
    ELF = "eyila",
    GOBLIN = "ngebo",
    HUMAN = "pan",
    DWARF = "ducim"
  },
  ["WORM"] = {
    ELF = "nema",
    GOBLIN = "osle",
    HUMAN = "slinpa",
    DWARF = "vesrul"
  },
  ["WRAITH"] = {
    ELF = "athara",
    GOBLIN = "mato",
    HUMAN = "zothrol",
    DWARF = "urosh"
  },
  ["WRATH"] = {
    ELF = "thÃ²seri",
    GOBLIN = "Ã¢ro",
    HUMAN = "golo",
    DWARF = "akith"
  },
  ["WRETCH"] = {
    ELF = "cicetha",
    GOBLIN = "aglo",
    HUMAN = "gumse",
    DWARF = "lÃªrush"
  },
  ["YARN"] = {
    ELF = "ire",
    GOBLIN = "nasÃª",
    HUMAN = "Ã¡to",
    DWARF = "ethÃ­r"
  },
  ["YEAR"] = {
    ELF = "emÃ©ne",
    GOBLIN = "usle",
    HUMAN = "tol",
    DWARF = "Ã®d"
  },
  ["YEARLING"] = {
    ELF = "aÃ¿ara",
    GOBLIN = "otub",
    HUMAN = "leteng",
    DWARF = "budam"
  },
  ["YELLOW"] = {
    ELF = "yame",
    GOBLIN = "stoko",
    HUMAN = "sutad",
    DWARF = "inol"
  },
  ["YORE"] = {
    ELF = "lirena",
    GOBLIN = "stusto",
    HUMAN = "uthral",
    DWARF = "okang"
  },
  ["YOUNG"] = {
    ELF = "Ã¿Ã¬ce",
    GOBLIN = "xoxo",
    HUMAN = "setshi",
    DWARF = "ging"
  },
  ["YOUTH"] = {
    ELF = "capi",
    GOBLIN = "uznuk",
    HUMAN = "kethi",
    DWARF = "rilem"
  },
  ["ZEAL"] = {
    ELF = "careme",
    GOBLIN = "otstÃ«",
    HUMAN = "issok",
    DWARF = "kizest"
  },
  ["ZEALOT"] = {
    ELF = "gifama",
    GOBLIN = "noslong",
    HUMAN = "tithrÃ¡",
    DWARF = "kebÃ¶sh"
  },
  ["ZEPHYR"] = {
    ELF = "defiyi",
    GOBLIN = "umxox",
    HUMAN = "Ã±ithpa",
    DWARF = "shesam"
  },
  ["EARTH"] = {
    ELF = "saba",
    GOBLIN = "usluk",
    HUMAN = "etru",
    DWARF = "ber"
  },
  ["ARTIFACT"] = {
    ELF = "ethÃ³ca",
    GOBLIN = "anust",
    HUMAN = "ricdil",
    DWARF = "zan"
  },
  ["BED"] = {
    ELF = "sira",
    GOBLIN = "zozax",
    HUMAN = "ina",
    DWARF = "zust"
  },
  ["BUD"] = {
    ELF = "alisa",
    GOBLIN = "slospo",
    HUMAN = "nifih",
    DWARF = "enshal"
  },
  ["CAVORT"] = {
    ELF = "liqui",
    GOBLIN = "smal",
    HUMAN = "bihe",
    DWARF = "nastid"
  },
  ["COMMON"] = {
    ELF = "lade",
    GOBLIN = "ngozo",
    HUMAN = "romo",
    DWARF = "ultÃ¨r"
  },
  ["DAUB"] = {
    ELF = "wama",
    GOBLIN = "ogzu",
    HUMAN = "legu",
    DWARF = "ag"
  },
  ["DESERT"] = {
    ELF = "avetho",
    GOBLIN = "slosno",
    HUMAN = "asto",
    DWARF = "zareth"
  },
  ["DESSERT"] = {
    ELF = "laci",
    GOBLIN = "umsest",
    HUMAN = "ismir",
    DWARF = "tislam"
  },
  ["DIAMOND"] = {
    ELF = "akera",
    GOBLIN = "tusnung",
    HUMAN = "palath",
    DWARF = "doren"
  },
  ["DOMAIN"] = {
    ELF = "elathu",
    GOBLIN = "zÃ»za",
    HUMAN = "udon",
    DWARF = "rÃ³th"
  },
  ["DREAM"] = {
    ELF = "tharama",
    GOBLIN = "ongas",
    HUMAN = "kamca",
    DWARF = "nÃ¥zom"
  },
  ["TIN"] = {
    ELF = "thono",
    GOBLIN = "unstÃ´",
    HUMAN = "irnat",
    DWARF = "akrul"
  },
  ["COPPER"] = {
    ELF = "canÃ²",
    GOBLIN = "saxo",
    HUMAN = "gugir",
    DWARF = "gusil"
  },
  ["BRONZE"] = {
    ELF = "dagi",
    GOBLIN = "susÃ¤l",
    HUMAN = "zobsha",
    DWARF = "kilrud"
  },
  ["GRANITE"] = {
    ELF = "bamo",
    GOBLIN = "orux",
    HUMAN = "quab",
    DWARF = "lolok"
  },
  ["FANCY"] = {
    ELF = "vipa",
    GOBLIN = "smÃ¶rtuk",
    HUMAN = "dastre",
    DWARF = "lemlor"
  },
  ["FARM"] = {
    ELF = "tÃ²bafÃ­",
    GOBLIN = "gotÃ¥m",
    HUMAN = "ab",
    DWARF = "ivom"
  },
  ["FIELD"] = {
    ELF = "lora",
    GOBLIN = "xunust",
    HUMAN = "jeha",
    DWARF = "fikuk"
  },
  ["FROTH"] = {
    ELF = "laceci",
    GOBLIN = "stuxul",
    HUMAN = "ukla",
    DWARF = "gulgun"
  },
  ["GENIUS"] = {
    ELF = "ariva",
    GOBLIN = "spukom",
    HUMAN = "sula",
    DWARF = "kast"
  },
  ["GLACIER"] = {
    ELF = "vaci",
    GOBLIN = "tÃ»beb",
    HUMAN = "shace",
    DWARF = "usir"
  },
  ["GURGLE"] = {
    ELF = "quadere",
    GOBLIN = "zok",
    HUMAN = "bebdÃ¡",
    DWARF = "sodzul"
  },
  ["IMPALE"] = {
    ELF = "retha",
    GOBLIN = "nokud",
    HUMAN = "Ã¡tux",
    DWARF = "stÃ²kÃ¯d"
  },
  ["JOIN"] = {
    ELF = "dala",
    GOBLIN = "ebrog",
    HUMAN = "kicu",
    DWARF = "etas"
  },
  ["JADE"] = {
    ELF = "anara",
    GOBLIN = "toslu",
    HUMAN = "kesmel",
    DWARF = "otil"
  },
  ["IVORY"] = {
    ELF = "ciquara",
    GOBLIN = "stuz",
    HUMAN = "bemeh",
    DWARF = "sosad"
  },
  ["LAND"] = {
    ELF = "lina",
    GOBLIN = "smaksmo",
    HUMAN = "tar",
    DWARF = "nÃ¯r"
  },
  ["LATHER"] = {
    ELF = "quÃ­leli",
    GOBLIN = "osno",
    HUMAN = "zangur",
    DWARF = "anban"
  },
  ["LIMP"] = {
    ELF = "binoli",
    GOBLIN = "eng",
    HUMAN = "cub",
    DWARF = "dithbish"
  },
  ["LUCID"] = {
    ELF = "leni",
    GOBLIN = "emgon",
    HUMAN = "halir",
    DWARF = "ekir"
  },
  ["MOUNTAIN"] = {
    ELF = "thele",
    GOBLIN = "ngosla",
    HUMAN = "thakom",
    DWARF = "onol"
  },
  ["MUCUS"] = {
    ELF = "lathi",
    GOBLIN = "osnong",
    HUMAN = "gulsheb",
    DWARF = "godum"
  },
  ["PATTERN"] = {
    ELF = "lalala",
    GOBLIN = "spÃ¶sp",
    HUMAN = "rope",
    DWARF = "lÃ®lar"
  },
  ["PEBBLE"] = {
    ELF = "ata",
    GOBLIN = "aba",
    HUMAN = "reb",
    DWARF = "ib"
  },
  ["BOULDER"] = {
    ELF = "saro",
    GOBLIN = "stob",
    HUMAN = "mudi",
    DWARF = "etur"
  },
  ["PETAL"] = {
    ELF = "lÃ­ceyi",
    GOBLIN = "suslem",
    HUMAN = "bese",
    DWARF = "rithul"
  },
  ["DROPLET"] = {
    ELF = "niri",
    GOBLIN = "snexÃ¥",
    HUMAN = "timta",
    DWARF = "Ã³both"
  },
  ["PINNACLE"] = {
    ELF = "ilo",
    GOBLIN = "engon",
    HUMAN = "isa",
    DWARF = "al"
  },
  ["PLAIN"] = {
    ELF = "yeme",
    GOBLIN = "keng",
    HUMAN = "leba",
    DWARF = "zimkel"
  },
  ["PLAINADJ"] = {
    ELF = "levo",
    GOBLIN = "og",
    HUMAN = "othi",
    DWARF = "bimmon"
  },
  ["POINT"] = {
    ELF = "cila",
    GOBLIN = "spumnod",
    HUMAN = "xidel",
    DWARF = "Ã¤kil"
  },
  ["POT"] = {
    ELF = "momo",
    GOBLIN = "ag",
    HUMAN = "utag",
    DWARF = "tezad"
  },
  ["PRAIRIE"] = {
    ELF = "elana",
    GOBLIN = "strogag",
    HUMAN = "nebo",
    DWARF = "lÃ¢ven"
  },
  ["RUSH"] = {
    ELF = "vime",
    GOBLIN = "udat",
    HUMAN = "ete",
    DWARF = "sashas"
  },
  ["SLAP"] = {
    ELF = "laca",
    GOBLIN = "odom",
    HUMAN = "alat",
    DWARF = "sezuk"
  },
  ["SLEEVE"] = {
    ELF = "elema",
    GOBLIN = "lodsusm",
    HUMAN = "nac",
    DWARF = "saneb"
  },
  ["SPECK"] = {
    ELF = "idi",
    GOBLIN = "ngobo",
    HUMAN = "icuk",
    DWARF = "kik"
  },
  ["STEPPE"] = {
    ELF = "ilare",
    GOBLIN = "egun",
    HUMAN = "kost",
    DWARF = "dasnast"
  },
  ["TENTACLE"] = {
    ELF = "vimara",
    GOBLIN = "spun",
    HUMAN = "nenpe",
    DWARF = "itÃªg"
  },
  ["TEST"] = {
    ELF = "odata",
    GOBLIN = "Ã¶x",
    HUMAN = "oÃ±ust",
    DWARF = "okil"
  },
  ["TROT"] = {
    ELF = "adapi",
    GOBLIN = "anusp",
    HUMAN = "lofi",
    DWARF = "esis"
  },
  ["TUB"] = {
    ELF = "onapu",
    GOBLIN = "onoz",
    HUMAN = "urir",
    DWARF = "buris"
  },
  ["TUBE"] = {
    ELF = "cinami",
    GOBLIN = "ospe",
    HUMAN = "ilum",
    DWARF = "ecem"
  },
  ["TUNDRA"] = {
    ELF = "zepave",
    GOBLIN = "strasnu",
    HUMAN = "tor",
    DWARF = "kekath"
  },
  ["UN"] = {
    ELF = "seno",
    GOBLIN = "rot",
    HUMAN = "ob",
    DWARF = "nas"
  },
  ["WADDLE"] = {
    ELF = "nima",
    GOBLIN = "ukuz",
    HUMAN = "pima",
    DWARF = "nursher"
  },
  ["WEALTH"] = {
    ELF = "rano",
    GOBLIN = "sloron",
    HUMAN = "ostri",
    DWARF = "limÃ¢r"
  },
  ["WEEVIL"] = {
    ELF = "sifina",
    GOBLIN = "smunxaz",
    HUMAN = "kithpa",
    DWARF = "sostet"
  },
  ["WHIM"] = {
    ELF = "cipi",
    GOBLIN = "arug",
    HUMAN = "mizbo",
    DWARF = "ken"
  },
  ["WHIRL"] = {
    ELF = "elira",
    GOBLIN = "tud",
    HUMAN = "amil",
    DWARF = "estil"
  },
  ["WORLD"] = {
    ELF = "teyo",
    GOBLIN = "buzong",
    HUMAN = "onra",
    DWARF = "oram"
  },
  ["DESERTVERB"] = {
    ELF = "abita",
    GOBLIN = "kul",
    HUMAN = "rulku",
    DWARF = "galthor"
  },
  ["FANCYVERB"] = {
    ELF = "dita",
    GOBLIN = "rÃ«kusm",
    HUMAN = "pim",
    DWARF = "nefek"
  },
  ["LIMPVERB"] = {
    ELF = "fala",
    GOBLIN = "snar",
    HUMAN = "ilur",
    DWARF = "gabet"
  },
  ["POINTVERB"] = {
    ELF = "mipa",
    GOBLIN = "snuddu",
    HUMAN = "es",
    DWARF = "idok"
  },
  ["PANTOMIME"] = {
    ELF = "taviti",
    GOBLIN = "olax",
    HUMAN = "dinrit",
    DWARF = "tetthush"
  },
  ["SLUDGE"] = {
    ELF = "paro",
    GOBLIN = "mesle",
    HUMAN = "pupi",
    DWARF = "ukath"
  },
  ["GOO"] = {
    ELF = "eyutho",
    GOBLIN = "stokgor",
    HUMAN = "luggu",
    DWARF = "igang"
  },
  ["REALM"] = {
    ELF = "camade",
    GOBLIN = "smata",
    HUMAN = "omon",
    DWARF = "ushul"
  },
  ["PLANE"] = {
    ELF = "athira",
    GOBLIN = "mon",
    HUMAN = "ramul",
    DWARF = "sil"
  },
  ["DIMENSION"] = {
    ELF = "defÃ­ni",
    GOBLIN = "osmlo",
    HUMAN = "xah",
    DWARF = "kar"
  },
  ["UNIVERSE"] = {
    ELF = "ecamo",
    GOBLIN = "slozgo",
    HUMAN = "orid",
    DWARF = "thur"
  },
  ["PLANET"] = {
    ELF = "anenu",
    GOBLIN = "strasp",
    HUMAN = "thadar",
    DWARF = "nitom"
  },
  ["LIVID"] = {
    ELF = "yifi",
    GOBLIN = "ranum",
    HUMAN = "ush",
    DWARF = "azzin"
  },
  ["TEPID"] = {
    ELF = "dewe",
    GOBLIN = "usplo",
    HUMAN = "athrum",
    DWARF = "selen"
  },
  ["HONEST"] = {
    ELF = "thana",
    GOBLIN = "lobug",
    HUMAN = "kasat",
    DWARF = "gadan"
  },
  ["KINGDOM"] = {
    ELF = "araca",
    GOBLIN = "bonrosp",
    HUMAN = "behal",
    DWARF = "osor"
  },
  ["EMPIRE"] = {
    ELF = "rasima",
    GOBLIN = "mul",
    HUMAN = "dur",
    DWARF = "thalal"
  },
  ["CONFEDERATION"] = {
    ELF = "rimara",
    GOBLIN = "aslod",
    HUMAN = "anthath",
    DWARF = "onesh"
  },
  ["SIMPLE"] = {
    ELF = "delado",
    GOBLIN = "smÃ¤sta",
    HUMAN = "thon",
    DWARF = "guz"
  },
  ["TROOPER"] = {
    ELF = "ayero",
    GOBLIN = "ostÃ´ng",
    HUMAN = "omnol",
    DWARF = "Ãªsik"
  },
  ["CRIMSON"] = {
    ELF = "umola",
    GOBLIN = "tuku",
    HUMAN = "mithreb",
    DWARF = "thestar"
  },
  ["DUNE"] = {
    ELF = "vadane",
    GOBLIN = "aslud",
    HUMAN = "ador",
    DWARF = "astis"
  },
  ["DIRECT"] = {
    ELF = "aca",
    GOBLIN = "sog",
    HUMAN = "cor",
    DWARF = "Ã´tthat"
  },
  ["CLASH"] = {
    ELF = "esala",
    GOBLIN = "exuz",
    HUMAN = "osush",
    DWARF = "lisid"
  },
  ["FOREVER"] = {
    ELF = "yula",
    GOBLIN = "ustra",
    HUMAN = "oru",
    DWARF = "nalish"
  },
  ["SUBTLE"] = {
    ELF = "raniya",
    GOBLIN = "daz",
    HUMAN = "kashi",
    DWARF = "ozor"
  },
  ["PUPPET"] = {
    ELF = "arepa",
    GOBLIN = "ungu",
    HUMAN = "tustral",
    DWARF = "ceshfot"
  },
  ["HEGEMON"] = {
    ELF = "athelo",
    GOBLIN = "rogÃ»t",
    HUMAN = "sapa",
    DWARF = "dok"
  },
  ["AMAZE"] = {
    ELF = "vole",
    GOBLIN = "kangsu",
    HUMAN = "zilta",
    DWARF = "edos"
  },
  ["ALCHEMY"] = {
    ELF = "zamesi",
    GOBLIN = "esnu",
    HUMAN = "jasmuk",
    DWARF = "anzish"
  },
  ["INSIGHT"] = {
    ELF = "nami",
    GOBLIN = "zodod",
    HUMAN = "pabat",
    DWARF = "lÃ»k"
  },
  ["UNION"] = {
    ELF = "eva",
    GOBLIN = "bongnguk",
    HUMAN = "gil",
    DWARF = "semor"
  },
  ["CONFEDERACY"] = {
    ELF = "yedÃ©le",
    GOBLIN = "dukxong",
    HUMAN = "pesor",
    DWARF = "mulÃ¥sh"
  },
  ["SPEAK"] = {
    ELF = "lelo",
    GOBLIN = "astom",
    HUMAN = "mita",
    DWARF = "Ã¢m"
  },
  ["SPEAKER"] = {
    ELF = "lere",
    GOBLIN = "rumux",
    HUMAN = "mastrosp",
    DWARF = "kutam"
  },
  ["PERSUADE"] = {
    ELF = "amare",
    GOBLIN = "otar",
    HUMAN = "thram",
    DWARF = "eges"
  },
  ["PERSUADER"] = {
    ELF = "theveme",
    GOBLIN = "gerthu",
    HUMAN = "thudu",
    DWARF = "fimshel"
  },
  ["CONTROL"] = {
    ELF = "ade",
    GOBLIN = "ngure",
    HUMAN = "kas",
    DWARF = "egul"
  },
  ["CONTROLLER"] = {
    ELF = "darala",
    GOBLIN = "Ã¶d",
    HUMAN = "lekla",
    DWARF = "tesum"
  },
  ["WORKER"] = {
    ELF = "ipana",
    GOBLIN = "otut",
    HUMAN = "inan",
    DWARF = "cubor"
  },
  ["BASIC"] = {
    ELF = "esame",
    GOBLIN = "kugme",
    HUMAN = "isun",
    DWARF = "enseb"
  },
  ["SYSTEM"] = {
    ELF = "eritha",
    GOBLIN = "obsÃ¥r",
    HUMAN = "histek",
    DWARF = "idith"
  },
  ["RAY"] = {
    ELF = "iya",
    GOBLIN = "zozusp",
    HUMAN = "ile",
    DWARF = "edim"
  },
  ["TARGET"] = {
    ELF = "thÃ²se",
    GOBLIN = "sÃ»tu",
    HUMAN = "siti",
    DWARF = "vetek"
  },
  ["BANK"] = {
    ELF = "erani",
    GOBLIN = "tuntust",
    HUMAN = "adet",
    DWARF = "gÃ©rig"
  },
  ["CLEAN"] = {
    ELF = "reya",
    GOBLIN = "ustu",
    HUMAN = "enil",
    DWARF = "lecad"
  },
  ["DRIVE"] = {
    ELF = "iyilo",
    GOBLIN = "dospo",
    HUMAN = "ratheg",
    DWARF = "sterus"
  },
  ["SOAR"] = {
    ELF = "aya",
    GOBLIN = "aksput",
    HUMAN = "peme",
    DWARF = "umÃ¥m"
  },
  ["GLORY"] = {
    ELF = "kara",
    GOBLIN = "omuk",
    HUMAN = "an",
    DWARF = "anil"
  },
  ["DISMAL"] = {
    ELF = "malatha",
    GOBLIN = "ruz",
    HUMAN = "wuthrog",
    DWARF = "nobang"
  },
  ["RADIANCE"] = {
    ELF = "irami",
    GOBLIN = "elo",
    HUMAN = "posa",
    DWARF = "atÃªsh"
  },
  ["PINE"] = {
    ELF = "bÃ¬lalo",
    GOBLIN = "bog",
    HUMAN = "kafit",
    DWARF = "umril"
  },
  ["MESSIAH"] = {
    ELF = "leyara",
    GOBLIN = "mudob",
    HUMAN = "zulur",
    DWARF = "milol"
  },
  ["CRAFT"] = {
    ELF = "nedu",
    GOBLIN = "odan",
    HUMAN = "specut",
    DWARF = "rigÃ²th"
  },
  ["LABOR"] = {
    ELF = "equa",
    GOBLIN = "akul",
    HUMAN = "ebe",
    DWARF = "Ã¨rith"
  },
  ["DISCOVER"] = {
    ELF = "overe",
    GOBLIN = "omzom",
    HUMAN = "shosÃ¡",
    DWARF = "thazor"
  },
  ["PROLIFERATE"] = {
    ELF = "irada",
    GOBLIN = "ngasad",
    HUMAN = "eÃ±asm",
    DWARF = "gashcoz"
  },
  ["CHUNK"] = {
    ELF = "niba",
    GOBLIN = "osme",
    HUMAN = "gorve",
    DWARF = "bor"
  },
  ["SLIP"] = {
    ELF = "senawi",
    GOBLIN = "sluro",
    HUMAN = "gole",
    DWARF = "fÃ´ker"
  },
  ["SLIDE"] = {
    ELF = "mabo",
    GOBLIN = "oxstrum",
    HUMAN = "ciro",
    DWARF = "megid"
  },
  ["SINGLE"] = {
    ELF = "afate",
    GOBLIN = "spez",
    HUMAN = "luh",
    DWARF = "elik"
  },
  ["PICK"] = {
    ELF = "mubara",
    GOBLIN = "otez",
    HUMAN = "tekud",
    DWARF = "tekkud"
  },
  ["TONGS"] = {
    ELF = "aslefÃ¬",
    GOBLIN = "smad",
    HUMAN = "ilre",
    DWARF = "olin"
  },
  ["PERMANENCY"] = {
    ELF = "yara",
    GOBLIN = "uzur",
    HUMAN = "lar",
    DWARF = "Ã¬rlom"
  },
  ["RESPONSIBLE"] = {
    ELF = "lithu",
    GOBLIN = "obuz",
    HUMAN = "kammat",
    DWARF = "stemel"
  },
  ["REQUIRE"] = {
    ELF = "enotho",
    GOBLIN = "eted",
    HUMAN = "tikes",
    DWARF = "inem"
  },
  ["ROOTVERB"] = {
    ELF = "dene",
    GOBLIN = "ostosp",
    HUMAN = "duli",
    DWARF = "lulÃ¢r"
  },
  ["BLIZZARD"] = {
    ELF = "ethela",
    GOBLIN = "xodu",
    HUMAN = "rismal",
    DWARF = "zolak"
  },
  ["GENERAL"] = {
    ELF = "carila",
    GOBLIN = "turu",
    HUMAN = "caÃ±ar",
    DWARF = "gÃ¤rem"
  },
  ["MEMORY"] = {
    ELF = "nÃ¨metho",
    GOBLIN = "tok",
    HUMAN = "arkur",
    DWARF = "gidur"
  },
  ["CONSTRUCT"] = {
    ELF = "arabe",
    GOBLIN = "rom",
    HUMAN = "gisu",
    DWARF = "aban"
  },
  ["LAMB"] = {
    ELF = "milema",
    GOBLIN = "tol",
    HUMAN = "shishen",
    DWARF = "nebÃ¯n"
  },
  ["TOAST"] = {
    ELF = "emafi",
    GOBLIN = "tul",
    HUMAN = "mastrod",
    DWARF = "zasgim"
  },
  ["GROSS"] = {
    ELF = "fitha",
    GOBLIN = "spÃ¤stngux",
    HUMAN = "fawko",
    DWARF = "thÃ³lthod"
  },
  ["PADDLE"] = {
    ELF = "apa",
    GOBLIN = "dak",
    HUMAN = "abe",
    DWARF = "iden"
  },
  ["COUNCIL"] = {
    ELF = "Ã³lomi",
    GOBLIN = "spÃ¥s",
    HUMAN = "Ã±ilun",
    DWARF = "Ã¶ssek"
  },
  ["COUNSEL"] = {
    ELF = "anomi",
    GOBLIN = "raslost",
    HUMAN = "nisam",
    DWARF = "amkol"
  },
  ["GNARLED"] = {
    ELF = "ruwire",
    GOBLIN = "damuz",
    HUMAN = "nupash",
    DWARF = "lÃ¶bor"
  },
  ["STUMP"] = {
    ELF = "mÃ²fi",
    GOBLIN = "spung",
    HUMAN = "sothmu",
    DWARF = "shÃ¹rrat"
  },
  ["NAUGHTY"] = {
    ELF = "yeÃ§aÃ¿a",
    GOBLIN = "emo",
    HUMAN = "jono",
    DWARF = "kÃªdnath"
  },
  ["PLAY FUN"] = {
    ELF = "mithe",
    GOBLIN = "lungo",
    HUMAN = "beru",
    DWARF = "titthal"
  },
  ["PLAY PERFORM"] = {
    ELF = "quathari",
    GOBLIN = "osles",
    HUMAN = "stathra",
    DWARF = "stistrÃ¤s"
  },
  ["FLIMSY"] = {
    ELF = "rÃ©ne",
    GOBLIN = "xosp",
    HUMAN = "ledi",
    DWARF = "tetist"
  },
  ["GREATER"] = {
    ELF = "lale",
    GOBLIN = "osmosm",
    HUMAN = "ing",
    DWARF = "riras"
  },
  ["GREATEST"] = {
    ELF = "lira",
    GOBLIN = "obe",
    HUMAN = "illud",
    DWARF = "tÃ¶ras"
  },
  ["LESSER"] = {
    ELF = "fime",
    GOBLIN = "smoxÃ¥",
    HUMAN = "ul",
    DWARF = "gekur"
  },
  ["LEAST"] = {
    ELF = "fumi",
    GOBLIN = "spub",
    HUMAN = "ugam",
    DWARF = "gudos"
  },
  ["BEARD"] = {
    ELF = "eslome",
    GOBLIN = "xubngesp",
    HUMAN = "resmi",
    DWARF = "durad"
  },
  ["DREAD"] = {
    ELF = "luthaÃ¿Ã¨",
    GOBLIN = "ngebzo",
    HUMAN = "lodraz",
    DWARF = "zÃªvut"
  },
  ["WALL"] = {
    ELF = "ferale",
    GOBLIN = "umÃ¢",
    HUMAN = "olo",
    DWARF = "adil"
  },
  ["WALLOW"] = {
    ELF = "Ã²nebe",
    GOBLIN = "nokut",
    HUMAN = "stramo",
    DWARF = "ngesgÃ¤s"
  },
  ["TAX"] = {
    ELF = "facÃ­",
    GOBLIN = "angot",
    HUMAN = "luto",
    DWARF = "stettad"
  },
  ["FRAGRANCE"] = {
    ELF = "camela",
    GOBLIN = "mÃ»ra",
    HUMAN = "adil",
    DWARF = "shosÃªl"
  },
  ["LANTERN"] = {
    ELF = "lepe",
    GOBLIN = "snogÃ´ng",
    HUMAN = "seba",
    DWARF = "udil"
  },
  ["TORCH"] = {
    ELF = "eti",
    GOBLIN = "lasut",
    HUMAN = "islas",
    DWARF = "litast"
  },
  ["WATER"] = {
    ELF = "alu",
    GOBLIN = "esp",
    HUMAN = "thomo",
    DWARF = "arel"
  },
  ["WINE"] = {
    ELF = "ipivi",
    GOBLIN = "Ã´lsmu",
    HUMAN = "tista",
    DWARF = "otin"
  },
  ["LINE"] = {
    ELF = "inupi",
    GOBLIN = "tamsmu",
    HUMAN = "kon",
    DWARF = "vel"
  },
  ["MINE"] = {
    ELF = "cÃ¨thutha",
    GOBLIN = "ngogngo",
    HUMAN = "bora",
    DWARF = "avuz"
  },
  ["WAX"] = {
    ELF = "imepe",
    GOBLIN = "tungÃ»",
    HUMAN = "ganuh",
    DWARF = "rithlut"
  },
  ["SHOVE"] = {
    ELF = "amo",
    GOBLIN = "ngasmuk",
    HUMAN = "bathru",
    DWARF = "tomus"
  },
  ["SHOVEL"] = {
    ELF = "nÃ¬Ã¿atha",
    GOBLIN = "ospa",
    HUMAN = "shebi",
    DWARF = "dugan"
  },
  ["MELT"] = {
    ELF = "cane",
    GOBLIN = "luzo",
    HUMAN = "mÃ¡kath",
    DWARF = "kalal"
  },
  ["WRACK"] = {
    ELF = "yithe",
    GOBLIN = "tamo",
    HUMAN = "upan",
    DWARF = "shoshin"
  },
  ["GLITTER"] = {
    ELF = "fecici",
    GOBLIN = "dadu",
    HUMAN = "pena",
    DWARF = "eser"
  },
  ["SPARK"] = {
    ELF = "niweni",
    GOBLIN = "olsmo",
    HUMAN = "ustrÃ¡",
    DWARF = "Ã®bmat"
  },
  ["SPARKLE"] = {
    ELF = "epeve",
    GOBLIN = "smaz",
    HUMAN = "tiquo",
    DWARF = "kebul"
  },
  ["FLASH"] = {
    ELF = "cayi",
    GOBLIN = "lesmnast",
    HUMAN = "ejas",
    DWARF = "asiz"
  },
  ["GLEAM"] = {
    ELF = "eÃ¿i",
    GOBLIN = "unlo",
    HUMAN = "lecit",
    DWARF = "almÃ´sh"
  },
  ["RUN"] = {
    ELF = "ive",
    GOBLIN = "duba",
    HUMAN = "baze",
    DWARF = "rur"
  },
  ["DASH"] = {
    ELF = "varano",
    GOBLIN = "umkost",
    HUMAN = "atra",
    DWARF = "rutod"
  },
  ["SAVANT"] = {
    ELF = "mequema",
    GOBLIN = "strusnu",
    HUMAN = "enthep",
    DWARF = "vumom"
  },
  ["ROAR"] = {
    ELF = "omo",
    GOBLIN = "oza",
    HUMAN = "budo",
    DWARF = "orrun"
  },
  ["YELL"] = {
    ELF = "vafe",
    GOBLIN = "osmoz",
    HUMAN = "alÃ¡",
    DWARF = "taron"
  },
  ["ECHO"] = {
    ELF = "sanene",
    GOBLIN = "rusmo",
    HUMAN = "simo",
    DWARF = "sÃ¡rek"
  },
  ["HOLLOW"] = {
    ELF = "omethu",
    GOBLIN = "esnust",
    HUMAN = "usu",
    DWARF = "ugosh"
  },
  ["FULL"] = {
    ELF = "lema",
    GOBLIN = "mus",
    HUMAN = "enem",
    DWARF = "esmul"
  },
  ["EMPTY"] = {
    ELF = "cobesi",
    GOBLIN = "atob",
    HUMAN = "esh",
    DWARF = "kisat"
  },
  ["WORD"] = {
    ELF = "elina",
    GOBLIN = "sotuk",
    HUMAN = "pebu",
    DWARF = "il"
  },
  ["INTENSE"] = {
    ELF = "fava",
    GOBLIN = "ukust",
    HUMAN = "stram",
    DWARF = "rinul"
  },
  ["SAD"] = {
    ELF = "Ã­la",
    GOBLIN = "snelo",
    HUMAN = "saquel",
    DWARF = "mukar"
  },
  ["GLAD"] = {
    ELF = "Ã¿ithi",
    GOBLIN = "kose",
    HUMAN = "dacap",
    DWARF = "amkin"
  },
  ["TRAGEDY"] = {
    ELF = "nÃ³riwa",
    GOBLIN = "nozbÃ¤b",
    HUMAN = "smonguh",
    DWARF = "mosos"
  },
  ["BELL"] = {
    ELF = "ere",
    GOBLIN = "mube",
    HUMAN = "komo",
    DWARF = "rith"
  },
  ["BELLY"] = {
    ELF = "feta",
    GOBLIN = "ozsta",
    HUMAN = "nitho",
    DWARF = "tÃ²m"
  },
  ["TUMMY"] = {
    ELF = "miga",
    GOBLIN = "sluso",
    HUMAN = "uram",
    DWARF = "bugud"
  },
  ["SHOCK"] = {
    ELF = "riqui",
    GOBLIN = "malduz",
    HUMAN = "osplek",
    DWARF = "otung"
  },
  ["PONDER"] = {
    ELF = "meco",
    GOBLIN = "uztob",
    HUMAN = "atem",
    DWARF = "zoz"
  },
  ["PONDEROUS"] = {
    ELF = "cethÃ©da",
    GOBLIN = "zÃ¥r",
    HUMAN = "worna",
    DWARF = "umshad"
  },
  ["HEAVEN"] = {
    ELF = "pacila",
    GOBLIN = "ospÃ¶z",
    HUMAN = "caspa",
    DWARF = "dasÃ«l"
  },
  ["ROUND"] = {
    ELF = "thanemo",
    GOBLIN = "onla",
    HUMAN = "toke",
    DWARF = "lames"
  },
  ["ROUNDED"] = {
    ELF = "thinere",
    GOBLIN = "nasp",
    HUMAN = "warul",
    DWARF = "lavath"
  },
  ["UNSPEAKABLE"] = {
    ELF = "nini",
    GOBLIN = "rosm",
    HUMAN = "bareng",
    DWARF = "ozur"
  },
  ["UNTHINKABLE"] = {
    ELF = "nife",
    GOBLIN = "ulog",
    HUMAN = "odo",
    DWARF = "zotthol"
  },
  ["UNNAMEABLE"] = {
    ELF = "nica",
    GOBLIN = "xaslod",
    HUMAN = "osha",
    DWARF = "nan"
  },
  ["CALAMITY"] = {
    ELF = "carena",
    GOBLIN = "okust",
    HUMAN = "kadel",
    DWARF = "rorash"
  },
  ["CYCLOPEAN"] = {
    ELF = "sethere",
    GOBLIN = "Ã¶tstux",
    HUMAN = "boldol",
    DWARF = "nguteg"
  },
  ["TAME"] = {
    ELF = "bibawe",
    GOBLIN = "ab",
    HUMAN = "ega",
    DWARF = "Ã´sust"
  },
  ["UNTAMED"] = {
    ELF = "etho",
    GOBLIN = "ongnor",
    HUMAN = "serec",
    DWARF = "umÃ¤m"
  },
  ["BURST"] = {
    ELF = "ivatha",
    GOBLIN = "om",
    HUMAN = "bupe",
    DWARF = "instol"
  },
  ["METEOR"] = {
    ELF = "aleni",
    GOBLIN = "onsmost",
    HUMAN = "asa",
    DWARF = "kesting"
  },
  ["TRITE"] = {
    ELF = "mitifÃ¬",
    GOBLIN = "ngozong",
    HUMAN = "ofi",
    DWARF = "ebbus"
  },
  ["TRIFLE"] = {
    ELF = "faqua",
    GOBLIN = "et",
    HUMAN = "pastro",
    DWARF = "bobet"
  },
  ["RANK"] = {
    ELF = "Ã¹ba",
    GOBLIN = "ezak",
    HUMAN = "hubos",
    DWARF = "ong"
  },
  ["RANCOR"] = {
    ELF = "ofe",
    GOBLIN = "oxas",
    HUMAN = "ijal",
    DWARF = "zokgen"
  },
  ["BITTER"] = {
    ELF = "ufithe",
    GOBLIN = "zuspu",
    HUMAN = "ikash",
    DWARF = "rÃ¤duk"
  },
  ["SOUR"] = {
    ELF = "alecu",
    GOBLIN = "osa",
    HUMAN = "gujom",
    DWARF = "zunek"
  },
  ["DANGER"] = {
    ELF = "eduma",
    GOBLIN = "ugot",
    HUMAN = "ases",
    DWARF = "kezat"
  },
  ["IMPERVIOUS"] = {
    ELF = "derÃ¬le",
    GOBLIN = "tunar",
    HUMAN = "cucam",
    DWARF = "kadÃ¤n"
  },
  ["UNSWERVING"] = {
    ELF = "inime",
    GOBLIN = "asnut",
    HUMAN = "facak",
    DWARF = "sar"
  },
  ["SWAY"] = {
    ELF = "ceye",
    GOBLIN = "ustub",
    HUMAN = "nagwa",
    DWARF = "Ãªlbem"
  },
  ["LUXURY"] = {
    ELF = "salore",
    GOBLIN = "slusa",
    HUMAN = "lelgo",
    DWARF = "ertal"
  },
  ["EUPHORIA"] = {
    ELF = "arÃ­",
    GOBLIN = "stost",
    HUMAN = "justras",
    DWARF = "rÃ¢mol"
  },
  ["SCINTILLATE"] = {
    ELF = "thineli",
    GOBLIN = "spasnom",
    HUMAN = "nicast",
    DWARF = "girust"
  },
  ["DIVINE"] = {
    ELF = "mecala",
    GOBLIN = "ngungdub",
    HUMAN = "nirno",
    DWARF = "nabas"
  },
  ["DIVIDE"] = {
    ELF = "acira",
    GOBLIN = "gÃ¢masm",
    HUMAN = "ralsud",
    DWARF = "lozlok"
  },
  ["TAINT"] = {
    ELF = "poyife",
    GOBLIN = "Ã»sud",
    HUMAN = "slera",
    DWARF = "ongos"
  },
  ["CORRUPT"] = {
    ELF = "fadethe",
    GOBLIN = "ngot",
    HUMAN = "roth",
    DWARF = "shusug"
  },
  ["MALIGN SLANDER V"] = {
    ELF = "mimamu",
    GOBLIN = "urar",
    HUMAN = "ceku",
    DWARF = "tongus"
  },
  ["MALIGN ADJ"] = {
    ELF = "yeri",
    GOBLIN = "dosmu",
    HUMAN = "sathen",
    DWARF = "tustzal"
  },
  ["MALIGNANT"] = {
    ELF = "umathi",
    GOBLIN = "tog",
    HUMAN = "sloro",
    DWARF = "kÃ¹gneb"
  },
  ["TRUST"] = {
    ELF = "thebe",
    GOBLIN = "zukod",
    HUMAN = "moÃ±ol",
    DWARF = "gamil"
  },
  ["DISTRUST"] = {
    ELF = "paca",
    GOBLIN = "snadbo",
    HUMAN = "smoh",
    DWARF = "gingim"
  },
  ["TRUSTWORTHY"] = {
    ELF = "eyi",
    GOBLIN = "ubo",
    HUMAN = "emas",
    DWARF = "arin"
  },
  ["UNTRUSTWORTHY"] = {
    ELF = "manali",
    GOBLIN = "oma",
    HUMAN = "amast",
    DWARF = "govÃ»l"
  },
  ["DISHONEST"] = {
    ELF = "enavÃ©",
    GOBLIN = "musla",
    HUMAN = "ussmi",
    DWARF = "vetor"
  },
  ["BLIGHT"] = {
    ELF = "voma",
    GOBLIN = "stungo",
    HUMAN = "seroc",
    DWARF = "sharsid"
  },
  ["CUNNING"] = {
    ELF = "afi",
    GOBLIN = "smosto",
    HUMAN = "citast",
    DWARF = "nakis"
  },
  ["SLY"] = {
    ELF = "watÃ³tho",
    GOBLIN = "gor",
    HUMAN = "juthi",
    DWARF = "lanir"
  },
  ["RUSTIC"] = {
    ELF = "thatheci",
    GOBLIN = "zungspu",
    HUMAN = "momi",
    DWARF = "ikÃ¹l"
  },
  ["HOMELY"] = {
    ELF = "ayibi",
    GOBLIN = "kÃ¶ngan",
    HUMAN = "tedo",
    DWARF = "nakbab"
  },
  ["LONELY"] = {
    ELF = "geme",
    GOBLIN = "lezos",
    HUMAN = "metu",
    DWARF = "nimem"
  },
  ["LONESOME"] = {
    ELF = "lepi",
    GOBLIN = "osmgu",
    HUMAN = "pujor",
    DWARF = "numol"
  },
  ["CLOSE"] = {
    ELF = "eru",
    GOBLIN = "er",
    HUMAN = "adis",
    DWARF = "urol"
  },
  ["FORD"] = {
    ELF = "romimi",
    GOBLIN = "ongslun",
    HUMAN = "jirdo",
    DWARF = "atul"
  },
  ["WAY"] = {
    ELF = "abi",
    GOBLIN = "smastre",
    HUMAN = "ukap",
    DWARF = "deg"
  },
  ["WAYWARD"] = {
    ELF = "elenÃº",
    GOBLIN = "saz",
    HUMAN = "lestruh",
    DWARF = "onul"
  },
  ["BANDIT"] = {
    ELF = "veyico",
    GOBLIN = "ozÃ¶",
    HUMAN = "litop",
    DWARF = "Ã¤gash"
  },
  ["BRIGAND"] = {
    ELF = "tathe",
    GOBLIN = "Ã´sma",
    HUMAN = "ishdem",
    DWARF = "bogsosh"
  },
  ["MONSTER"] = {
    ELF = "nane",
    GOBLIN = "olngÃ¶",
    HUMAN = "slodi",
    DWARF = "ushang"
  },
  ["SENSE"] = {
    ELF = "cereni",
    GOBLIN = "zozo",
    HUMAN = "ecsha",
    DWARF = "emal"
  },
  ["INSENSITIVE"] = {
    ELF = "nemama",
    GOBLIN = "ut",
    HUMAN = "karze",
    DWARF = "ethzuth"
  },
  ["SENSUAL"] = {
    ELF = "alana",
    GOBLIN = "ozÃ¤",
    HUMAN = "ula",
    DWARF = "gathil"
  },
  ["ODOR"] = {
    ELF = "miceli",
    GOBLIN = "nusnak",
    HUMAN = "uhos",
    DWARF = "kebon"
  },
  ["MALODOROUS"] = {
    ELF = "thato",
    GOBLIN = "usngong",
    HUMAN = "slaru",
    DWARF = "sutung"
  },
  ["IGNORANT"] = {
    ELF = "Ã©ceti",
    GOBLIN = "snuzo",
    HUMAN = "bucsu",
    DWARF = "nizdast"
  },
  ["IGNOBLE"] = {
    ELF = "ise",
    GOBLIN = "lune",
    HUMAN = "uplesh",
    DWARF = "mimkot"
  },
  ["HUMBLE"] = {
    ELF = "rava",
    GOBLIN = "sogo",
    HUMAN = "emmun",
    DWARF = "vir"
  },
  ["MORAL"] = {
    ELF = "nayi",
    GOBLIN = "rodaz",
    HUMAN = "cobÃ¡r",
    DWARF = "tumam"
  },
  ["IMMORAL"] = {
    ELF = "nowe",
    GOBLIN = "usmstor",
    HUMAN = "soxa",
    DWARF = "osstam"
  },
  ["SUPERIOR"] = {
    ELF = "erifi",
    GOBLIN = "rasmÃ«sp",
    HUMAN = "kera",
    DWARF = "kulsim"
  },
  ["INFERIOR"] = {
    ELF = "ecide",
    GOBLIN = "strambe",
    HUMAN = "ath",
    DWARF = "gemis"
  },
  ["INFINITE"] = {
    ELF = "cerete",
    GOBLIN = "oruk",
    HUMAN = "kolob",
    DWARF = "Ãªr"
  },
  ["SABLE COLOR"] = {
    ELF = "tuthi",
    GOBLIN = "obosp",
    HUMAN = "jubu",
    DWARF = "fenok"
  },
  ["FELL CRUEL"] = {
    ELF = "malethe",
    GOBLIN = "slaxu",
    HUMAN = "shÃ¡dor",
    DWARF = "igrish"
  },
  ["FELL HIDE"] = {
    ELF = "inefa",
    GOBLIN = "nuspu",
    HUMAN = "bekat",
    DWARF = "urus"
  },
  ["PELT HIDE"] = {
    ELF = "cacame",
    GOBLIN = "uxo",
    HUMAN = "therset",
    DWARF = "rodem"
  },
  ["DIGNITY"] = {
    ELF = "iyane",
    GOBLIN = "ralu",
    HUMAN = "udir",
    DWARF = "zengod"
  },
  ["UNDIGNIFIED"] = {
    ELF = "niceÃ¿i",
    GOBLIN = "ostge",
    HUMAN = "injit",
    DWARF = "Ã­ster"
  },
  ["INDIGNATION"] = {
    ELF = "wiyi",
    GOBLIN = "ostzu",
    HUMAN = "sestah",
    DWARF = "luskal"
  },
  ["RIGHT BETTER"] = {
    ELF = "enore",
    GOBLIN = "nongnob",
    HUMAN = "nemen",
    DWARF = "kÃ¬rar"
  },
  ["ABSOLUTE"] = {
    ELF = "atÃ¬le",
    GOBLIN = "bok",
    HUMAN = "osa",
    DWARF = "ilas"
  },
  ["FAIR EVEN"] = {
    ELF = "ode",
    GOBLIN = "gaduz",
    HUMAN = "keje",
    DWARF = "anÃ»z"
  },
  ["FAIR COLOR"] = {
    ELF = "ewiwi",
    GOBLIN = "snustro",
    HUMAN = "bibe",
    DWARF = "angen"
  },
  ["SNARL"] = {
    ELF = "thithu",
    GOBLIN = "arÃ´sp",
    HUMAN = "vicu",
    DWARF = "desis"
  },
  ["LOYAL"] = {
    ELF = "oyÃ©le",
    GOBLIN = "ezusp",
    HUMAN = "omosh",
    DWARF = "damÃ¨l"
  },
  ["DISLOYAL"] = {
    ELF = "ori",
    GOBLIN = "tode",
    HUMAN = "pogast",
    DWARF = "assog"
  },
  ["HELP"] = {
    ELF = "pavi",
    GOBLIN = "xusp",
    HUMAN = "sudem",
    DWARF = "usen"
  },
  ["FRIEND"] = {
    ELF = "ramana",
    GOBLIN = "usnub",
    HUMAN = "oled",
    DWARF = "babin"
  },
  ["COURTESY"] = {
    ELF = "mirathi",
    GOBLIN = "Ã»n",
    HUMAN = "thabi",
    DWARF = "tustem"
  },
  ["CHEERFUL"] = {
    ELF = "firilÃ¬",
    GOBLIN = "Ã»st",
    HUMAN = "Ã±erib",
    DWARF = "debben"
  },
  ["THRIFT"] = {
    ELF = "Ã­Ã¿Ã­mo",
    GOBLIN = "lubsem",
    HUMAN = "ilosp",
    DWARF = "kabat"
  },
  ["BRAVERY"] = {
    ELF = "imase",
    GOBLIN = "rukku",
    HUMAN = "egu",
    DWARF = "Ã¢tast"
  },
  ["REVERE"] = {
    ELF = "fiya",
    GOBLIN = "espbo",
    HUMAN = "zicab",
    DWARF = "ebal"
  },
  ["VENERATE"] = {
    ELF = "obe",
    GOBLIN = "oka",
    HUMAN = "onuth",
    DWARF = "lanzil"
  },
  ["SALUTE"] = {
    ELF = "risa",
    GOBLIN = "dungo",
    HUMAN = "ejem",
    DWARF = "belar"
  },
  ["NATION"] = {
    ELF = "mememi",
    GOBLIN = "ust",
    HUMAN = "mong",
    DWARF = "solam"
  },
  ["DRINK"] = {
    ELF = "vafice",
    GOBLIN = "dÃ´rku",
    HUMAN = "dirlu",
    DWARF = "Ã³r"
  },
  ["CONSIDERATE"] = {
    ELF = "icifa",
    GOBLIN = "Ã»xo",
    HUMAN = "telsta",
    DWARF = "nucam"
  },
  ["CONVENIENT"] = {
    ELF = "aqueve",
    GOBLIN = "gol",
    HUMAN = "rafeb",
    DWARF = "letom"
  },
  ["INCONSIDERATE"] = {
    ELF = "fÃ­mu",
    GOBLIN = "od",
    HUMAN = "olud",
    DWARF = "mengthul"
  },
  ["INCONVENIENT"] = {
    ELF = "Ã­neri",
    GOBLIN = "sturo",
    HUMAN = "ulmog",
    DWARF = "thÃªmnol"
  },
  ["CONTINENT"] = {
    ELF = "fevÃ­la",
    GOBLIN = "slaku",
    HUMAN = "ero",
    DWARF = "linÃ²n"
  },
  ["FLIGHT"] = {
    ELF = "ilama",
    GOBLIN = "xusmasm",
    HUMAN = "soÃ±a",
    DWARF = "vuthil"
  },
  ["FLIGHTY"] = {
    ELF = "thethi",
    GOBLIN = "umsma",
    HUMAN = "secik",
    DWARF = "rersÃ®r"
  },
  ["GILD"] = {
    ELF = "caci",
    GOBLIN = "xosna",
    HUMAN = "kamde",
    DWARF = "oltar"
  },
  ["GUILD"] = {
    ELF = "refi",
    GOBLIN = "Ã¤t",
    HUMAN = "hibor",
    DWARF = "domas"
  },
  ["MERCHANT"] = {
    ELF = "ficemi",
    GOBLIN = "muk",
    HUMAN = "hathur",
    DWARF = "asmel"
  },
  ["TRADE"] = {
    ELF = "lathÃ¬",
    GOBLIN = "otsmor",
    HUMAN = "batow",
    DWARF = "nish"
  },
  ["PLAIT"] = {
    ELF = "erare",
    GOBLIN = "gon",
    HUMAN = "aspa",
    DWARF = "mamot"
  },
  ["BRAID"] = {
    ELF = "quali",
    GOBLIN = "bÃ»ku",
    HUMAN = "bugi",
    DWARF = "nakuth"
  },
  ["PLEAT"] = {
    ELF = "tefe",
    GOBLIN = "ngasmÃ¤",
    HUMAN = "iki",
    DWARF = "udist"
  },
  ["FOLD"] = {
    ELF = "ofa",
    GOBLIN = "logu",
    HUMAN = "gib",
    DWARF = "ost"
  },
  ["BUNION"] = {
    ELF = "betava",
    GOBLIN = "snosnu",
    HUMAN = "wewtuk",
    DWARF = "shadust"
  },
  ["UNCOMMON"] = {
    ELF = "ileca",
    GOBLIN = "okung",
    HUMAN = "nuto",
    DWARF = "morus"
  },
  ["RARE"] = {
    ELF = "cicane",
    GOBLIN = "zoslasp",
    HUMAN = "uler",
    DWARF = "akrel"
  },
  ["SCARCE"] = {
    ELF = "Ã©fi",
    GOBLIN = "espuz",
    HUMAN = "isel",
    DWARF = "kith"
  },
  ["REMARKABLE"] = {
    ELF = "vemi",
    GOBLIN = "usto",
    HUMAN = "arus",
    DWARF = "bomel"
  },
  ["UNREMARKABLE"] = {
    ELF = "ifÃ³",
    GOBLIN = "botu",
    HUMAN = "jamol",
    DWARF = "orngim"
  },
  ["SOLITARY"] = {
    ELF = "themi",
    GOBLIN = "ostuz",
    HUMAN = "oquil",
    DWARF = "ngubmul"
  },
  ["BEND"] = {
    ELF = "thiyo",
    GOBLIN = "asu",
    HUMAN = "puja",
    DWARF = "mat"
  },
  ["BLAME"] = {
    ELF = "abama",
    GOBLIN = "ragu",
    HUMAN = "shen",
    DWARF = "nulom"
  },
  ["BLAMELESS"] = {
    ELF = "nanina",
    GOBLIN = "zamÃ»",
    HUMAN = "olat",
    DWARF = "ustan"
  },
  ["TWIG"] = {
    ELF = "aye",
    GOBLIN = "use",
    HUMAN = "ak",
    DWARF = "buzat"
  },
  ["GIRDER"] = {
    ELF = "ceni",
    GOBLIN = "omkut",
    HUMAN = "gulo",
    DWARF = "thob"
  },
  ["TRUSS"] = {
    ELF = "irecu",
    GOBLIN = "ngotoz",
    HUMAN = "asthi",
    DWARF = "tilesh"
  },
  ["SKEWER"] = {
    ELF = "viye",
    GOBLIN = "asmu",
    HUMAN = "istpi",
    DWARF = "gecast"
  },
  ["SCULPT"] = {
    ELF = "cerethe",
    GOBLIN = "osplu",
    HUMAN = "uthra",
    DWARF = "aran"
  },
  ["TRESS"] = {
    ELF = "Ã¬mimi",
    GOBLIN = "tudo",
    HUMAN = "tiqua",
    DWARF = "stÃ«lmith"
  },
  ["LOCK HAIR"] = {
    ELF = "athina",
    GOBLIN = "mulu",
    HUMAN = "onec",
    DWARF = "dolil"
  },
  ["CURL"] = {
    ELF = "ewirÃ¨",
    GOBLIN = "ose",
    HUMAN = "luki",
    DWARF = "amem"
  },
  ["TUFT"] = {
    ELF = "thalÃº",
    GOBLIN = "stez",
    HUMAN = "thuthu",
    DWARF = "kasben"
  },
  ["MEAN NASTY"] = {
    ELF = "osata",
    GOBLIN = "alor",
    HUMAN = "strem",
    DWARF = "fashuk"
  },
  ["MEAN LOW"] = {
    ELF = "nÃ©tho",
    GOBLIN = "ozub",
    HUMAN = "gol",
    DWARF = "Ã»bom"
  },
  ["SHAME"] = {
    ELF = "yatha",
    GOBLIN = "tosp",
    HUMAN = "sur",
    DWARF = "mostod"
  },
  ["ASHAMED"] = {
    ELF = "nulasÃ³",
    GOBLIN = "nanggo",
    HUMAN = "engasp",
    DWARF = "mangrÃ²d"
  },
  ["STEAM"] = {
    ELF = "tayolÃ­",
    GOBLIN = "gomux",
    HUMAN = "xaked",
    DWARF = "keng"
  },
  ["FERN"] = {
    ELF = "ithithÃ­",
    GOBLIN = "sluslÃ¶r",
    HUMAN = "senre",
    DWARF = "odkish"
  },
  ["FERRY"] = {
    ELF = "litha",
    GOBLIN = "xosmreb",
    HUMAN = "cosla",
    DWARF = "roduk"
  },
  ["GULLY"] = {
    ELF = "Ã¿emeni",
    GOBLIN = "urut",
    HUMAN = "ithra",
    DWARF = "eggut"
  },
  ["WORRY"] = {
    ELF = "letha",
    GOBLIN = "omstu",
    HUMAN = "vit",
    DWARF = "bumal"
  },
  ["LION"] = {
    ELF = "alatha",
    GOBLIN = "dostom",
    HUMAN = "san",
    DWARF = "kurel"
  },
  ["CACTUS"] = {
    ELF = "masami",
    GOBLIN = "smudo",
    HUMAN = "stasbo",
    DWARF = "kithÃ¬n"
  },
  ["DESK"] = {
    ELF = "thÃ©mi",
    GOBLIN = "sÃ¥x",
    HUMAN = "edu",
    DWARF = "nurom"
  },
  ["BOTTLE"] = {
    ELF = "ithe",
    GOBLIN = "ostox",
    HUMAN = "ceru",
    DWARF = "shomad"
  },
  ["SHINGLE"] = {
    ELF = "oco",
    GOBLIN = "uddo",
    HUMAN = "buslÃ¡",
    DWARF = "doshet"
  },
  ["BLANKET"] = {
    ELF = "there",
    GOBLIN = "uspÃ¢b",
    HUMAN = "kado",
    DWARF = "lÃ¥l"
  },
  ["CLOUD"] = {
    ELF = "atera",
    GOBLIN = "Ã«straz",
    HUMAN = "atal",
    DWARF = "lun"
  },
  ["PLATE"] = {
    ELF = "lethine",
    GOBLIN = "ustug",
    HUMAN = "mori",
    DWARF = "kugik"
  },
  ["ROAD"] = {
    ELF = "fatha",
    GOBLIN = "lunzor",
    HUMAN = "udal",
    DWARF = "tulon"
  },
  ["HOUSE"] = {
    ELF = "feretha",
    GOBLIN = "usnu",
    HUMAN = "ettad",
    DWARF = "zoden"
  },
  ["BEAN"] = {
    ELF = "mawada",
    GOBLIN = "dugu",
    HUMAN = "seto",
    DWARF = "nangÃªs"
  },
  ["BLOCK DEFEND"] = {
    ELF = "canara",
    GOBLIN = "zemkom",
    HUMAN = "eslik",
    DWARF = "rifot"
  },
  ["BLOCK SQUARE"] = {
    ELF = "epuba",
    GOBLIN = "zobo",
    HUMAN = "xugot",
    DWARF = "kastar"
  },
  ["FOUNTAIN"] = {
    ELF = "ivi",
    GOBLIN = "osp",
    HUMAN = "subi",
    DWARF = "zefon"
  },
  ["PEARL"] = {
    ELF = "amayi",
    GOBLIN = "obasp",
    HUMAN = "kima",
    DWARF = "kovest"
  },
  ["PEAR"] = {
    ELF = "Ã­le",
    GOBLIN = "gurmus",
    HUMAN = "onmo",
    DWARF = "madush"
  },
  ["THIMBLE"] = {
    ELF = "ocathu",
    GOBLIN = "mek",
    HUMAN = "thrun",
    DWARF = "tÃ¥rem"
  },
  ["BUNNY"] = {
    ELF = "nede",
    GOBLIN = "koz",
    HUMAN = "nusbi",
    DWARF = "shÃ¨rel"
  },
  ["ROPE"] = {
    ELF = "imiwÃ¨",
    GOBLIN = "slusp",
    HUMAN = "idil",
    DWARF = "goden"
  },
  ["STRING"] = {
    ELF = "nale",
    GOBLIN = "slongu",
    HUMAN = "ip",
    DWARF = "birut"
  },
  ["WIRE"] = {
    ELF = "mopi",
    GOBLIN = "snug",
    HUMAN = "pis",
    DWARF = "shorast"
  },
  ["LASH"] = {
    ELF = "thepa",
    GOBLIN = "asmrar",
    HUMAN = "ramkal",
    DWARF = "meng"
  },
  ["SORCERY"] = {
    ELF = "ifu",
    GOBLIN = "spusp",
    HUMAN = "cespi",
    DWARF = "olthez"
  },
  ["SORCERER"] = {
    ELF = "ifo",
    GOBLIN = "stronol",
    HUMAN = "cadi",
    DWARF = "litez"
  },
  ["ENSORCEL"] = {
    ELF = "icibe",
    GOBLIN = "uslog",
    HUMAN = "cenan",
    DWARF = "mizÃªs"
  },
  ["BEWITCH"] = {
    ELF = "efaÃ¿i",
    GOBLIN = "sner",
    HUMAN = "mithrup",
    DWARF = "nonshut"
  },
  ["MAGICIAN"] = {
    ELF = "rimi",
    GOBLIN = "tusma",
    HUMAN = "ontha",
    DWARF = "lÃ¥rul"
  },
  ["CONJURE"] = {
    ELF = "nera",
    GOBLIN = "smob",
    HUMAN = "ispran",
    DWARF = "tusung"
  },
  ["CONJURER"] = {
    ELF = "macati",
    GOBLIN = "spabse",
    HUMAN = "astri",
    DWARF = "ullung"
  },
  ["ENCHANT"] = {
    ELF = "ewÃ¨",
    GOBLIN = "xestsu",
    HUMAN = "tadin",
    DWARF = "minbaz"
  },
  ["ENCHANTER"] = {
    ELF = "cenÃ³pi",
    GOBLIN = "stuk",
    HUMAN = "amkash",
    DWARF = "zethruk"
  },
  ["LANCE"] = {
    ELF = "thebi",
    GOBLIN = "Ã¢xstut",
    HUMAN = "angir",
    DWARF = "kÃ»buk"
  },
  ["LANCER"] = {
    ELF = "reri",
    GOBLIN = "spoku",
    HUMAN = "Ã±ita",
    DWARF = "kivish"
  },
  ["STINK"] = {
    ELF = "ifalo",
    GOBLIN = "geng",
    HUMAN = "smath",
    DWARF = "rithog"
  },
  ["FRECKLE"] = {
    ELF = "thimi",
    GOBLIN = "smoz",
    HUMAN = "icop",
    DWARF = "rabed"
  },
  ["PIMPLE"] = {
    ELF = "Ã¿itana",
    GOBLIN = "otus",
    HUMAN = "slege",
    DWARF = "rusest"
  },
  ["WART"] = {
    ELF = "wiÃ¿eve",
    GOBLIN = "tomom",
    HUMAN = "vuk",
    DWARF = "omtug"
  },
  ["BLOTCH"] = {
    ELF = "redo",
    GOBLIN = "amxo",
    HUMAN = "hocu",
    DWARF = "stektob"
  },
  ["CALLUS"] = {
    ELF = "Ã­ci",
    GOBLIN = "xun",
    HUMAN = "acmot",
    DWARF = "zimun"
  },
  ["WIND STORM"] = {
    ELF = "ametha",
    GOBLIN = "ospaz",
    HUMAN = "alu",
    DWARF = "num"
  },
  ["WIND CLOCK"] = {
    ELF = "Ã©litho",
    GOBLIN = "esmÃªn",
    HUMAN = "kortil",
    DWARF = "oslan"
  },
  ["HAZE"] = {
    ELF = "wetholi",
    GOBLIN = "rugo",
    HUMAN = "asu",
    DWARF = "mis"
  },
  ["SKIN"] = {
    ELF = "tipi",
    GOBLIN = "duspbu",
    HUMAN = "lubbe",
    DWARF = "salul"
  },
  ["SHIN"] = {
    ELF = "cana",
    GOBLIN = "omrab",
    HUMAN = "destis",
    DWARF = "langgud"
  },
  ["TORTURE"] = {
    ELF = "umethe",
    GOBLIN = "goxa",
    HUMAN = "manoth",
    DWARF = "mugshith"
  },
  ["TOOL"] = {
    ELF = "wanala",
    GOBLIN = "Ãªngan",
    HUMAN = "shem",
    DWARF = "lÃ²r"
  },
  ["SCHOLAR"] = {
    ELF = "naquina",
    GOBLIN = "mol",
    HUMAN = "rushÃ¡n",
    DWARF = "mishthem"
  },
  ["WEEP"] = {
    ELF = "cedi",
    GOBLIN = "odgu",
    HUMAN = "oda",
    DWARF = "sibnir"
  },
  ["MASSIVE"] = {
    ELF = "Ã©ra",
    GOBLIN = "rÃ»kest",
    HUMAN = "don",
    DWARF = "zansong"
  },
  ["LARGE"] = {
    ELF = "lacifa",
    GOBLIN = "sted",
    HUMAN = "lod",
    DWARF = "or"
  },
  ["SMALL"] = {
    ELF = "lifela",
    GOBLIN = "Ã´st",
    HUMAN = "semo",
    DWARF = "est"
  },
  ["LOAF"] = {
    ELF = "nedÃ¨",
    GOBLIN = "xusm",
    HUMAN = "dubmith",
    DWARF = "thistus"
  },
  ["TILE"] = {
    ELF = "Ã§ile",
    GOBLIN = "garspo",
    HUMAN = "lir",
    DWARF = "bot"
  },
  ["SPORT"] = {
    ELF = "lima",
    GOBLIN = "slet",
    HUMAN = "ol",
    DWARF = "aned"
  },
  ["SEARCH"] = {
    ELF = "sali",
    GOBLIN = "snungo",
    HUMAN = "uxen",
    DWARF = "absam"
  },
  ["STALE"] = {
    ELF = "iÃ§i",
    GOBLIN = "gung",
    HUMAN = "lolpo",
    DWARF = "vuzded"
  },
  ["FRESH"] = {
    ELF = "thaÃ¿ebo",
    GOBLIN = "okok",
    HUMAN = "esem",
    DWARF = "emet"
  },
  ["RUB"] = {
    ELF = "erÃ­",
    GOBLIN = "bÃ«bro",
    HUMAN = "onu",
    DWARF = "luzat"
  },
  ["WORTHY"] = {
    ELF = "cira",
    GOBLIN = "ospasm",
    HUMAN = "alle",
    DWARF = "duthal"
  },
  ["WORTHLESS"] = {
    ELF = "nafamo",
    GOBLIN = "obsto",
    HUMAN = "ubteng",
    DWARF = "cugshil"
  },
  ["FRIGHT"] = {
    ELF = "nÃ­yo",
    GOBLIN = "rosusm",
    HUMAN = "umtha",
    DWARF = "shasar"
  },
  ["REVOLTING"] = {
    ELF = "rurame",
    GOBLIN = "udstrum",
    HUMAN = "ishush",
    DWARF = "emdush"
  },
  ["DISGUST"] = {
    ELF = "quema",
    GOBLIN = "eblak",
    HUMAN = "mesgel",
    DWARF = "shungmag"
  },
  ["OUTRAGE"] = {
    ELF = "namice",
    GOBLIN = "ongor",
    HUMAN = "ratad",
    DWARF = "zar"
  },
  ["CRUEL"] = {
    ELF = "mino",
    GOBLIN = "dostngosp",
    HUMAN = "kitur",
    DWARF = "luror"
  },
  ["DEVIANT"] = {
    ELF = "thayama",
    GOBLIN = "dakus",
    HUMAN = "gath",
    DWARF = "manthul"
  },
  ["DEVIOUS"] = {
    ELF = "nitha",
    GOBLIN = "ostob",
    HUMAN = "tusus",
    DWARF = "sholkik"
  },
  ["FABULOUS"] = {
    ELF = "elethi",
    GOBLIN = "ukke",
    HUMAN = "taro",
    DWARF = "sankest"
  },
  ["MORALITY"] = {
    ELF = "cetele",
    GOBLIN = "spux",
    HUMAN = "coÃ±ar",
    DWARF = "othud"
  },
  ["IMMORALITY"] = {
    ELF = "wumaya",
    GOBLIN = "ago",
    HUMAN = "puva",
    DWARF = "ngithol"
  },
  ["SKIN VERB"] = {
    ELF = "feceve",
    GOBLIN = "olang",
    HUMAN = "kateng",
    DWARF = "udesh"
  },
  ["SKINNY"] = {
    ELF = "lini",
    GOBLIN = "nugusm",
    HUMAN = "kila",
    DWARF = "afen"
  },
  ["NARROW"] = {
    ELF = "renire",
    GOBLIN = "zesm",
    HUMAN = "eslat",
    DWARF = "dast"
  },
  ["GRIEF"] = {
    ELF = "comewi",
    GOBLIN = "Ã¤gu",
    HUMAN = "bethÃ¡s",
    DWARF = "nothis"
  },
  ["BELT"] = {
    ELF = "thÃ¬fi",
    GOBLIN = "Ãªngus",
    HUMAN = "xetan",
    DWARF = "Ã®mÃ¤z"
  },
  ["SANDAL"] = {
    ELF = "thazi",
    GOBLIN = "angkasp",
    HUMAN = "kuda",
    DWARF = "sosh"
  },
  ["FUTURE"] = {
    ELF = "nithara",
    GOBLIN = "exsmox",
    HUMAN = "kenom",
    DWARF = "zalud"
  },
  ["PAST"] = {
    ELF = "todi",
    GOBLIN = "snospda",
    HUMAN = "adre",
    DWARF = "geth"
  },
  ["PRESENT"] = {
    ELF = "ayu",
    GOBLIN = "totsmab",
    HUMAN = "ocna",
    DWARF = "udiz"
  },
  ["BITE"] = {
    ELF = "imici",
    GOBLIN = "ngul",
    HUMAN = "guki",
    DWARF = "nitig"
  },
  ["SPLIT"] = {
    ELF = "fenefe",
    GOBLIN = "stutom",
    HUMAN = "paro",
    DWARF = "ziksis"
  },
  ["BRASH"] = {
    ELF = "bara",
    GOBLIN = "snogspo",
    HUMAN = "pethar",
    DWARF = "midrim"
  },
  ["BRAZEN"] = {
    ELF = "nathÃ³de",
    GOBLIN = "atÃ´r",
    HUMAN = "thrasos",
    DWARF = "urthaz"
  },
  ["STRANGLE"] = {
    ELF = "wareci",
    GOBLIN = "sunga",
    HUMAN = "rÃ¡lid",
    DWARF = "vuknud"
  },
  ["GALLOWS"] = {
    ELF = "bitafe",
    GOBLIN = "ungod",
    HUMAN = "lotash",
    DWARF = "sÃ¯sal"
  },
  ["MUSCLE"] = {
    ELF = "dana",
    GOBLIN = "rulasm",
    HUMAN = "sina",
    DWARF = "thum"
  },
  ["DIM"] = {
    ELF = "ethili",
    GOBLIN = "sloslud",
    HUMAN = "oÃ±ir",
    DWARF = "arÃ¶sh"
  },
  ["SPURT"] = {
    ELF = "fafire",
    GOBLIN = "xosun",
    HUMAN = "gopet",
    DWARF = "guthstak"
  },
  ["GRAVEL"] = {
    ELF = "niye",
    GOBLIN = "asten",
    HUMAN = "rud",
    DWARF = "asÃ«n"
  },
  ["RISK"] = {
    ELF = "semili",
    GOBLIN = "gonguk",
    HUMAN = "sirep",
    DWARF = "neshast"
  },
  ["CHANCE"] = {
    ELF = "ceÃ¿eca",
    GOBLIN = "onga",
    HUMAN = "ishas",
    DWARF = "tenshed"
  },
  ["CHANNEL"] = {
    ELF = "teze",
    GOBLIN = "osnaz",
    HUMAN = "innah",
    DWARF = "catten"
  },
  ["MIRTH"] = {
    ELF = "aleÃ¿a",
    GOBLIN = "kunam",
    HUMAN = "mebas",
    DWARF = "lÃªgan"
  },
  ["GLEE"] = {
    ELF = "aÃ¿epa",
    GOBLIN = "taslo",
    HUMAN = "raji",
    DWARF = "Ã lil"
  },
  ["VICTIM"] = {
    ELF = "nafalo",
    GOBLIN = "zubar",
    HUMAN = "nesa",
    DWARF = "nukad"
  },
  ["STRANGER"] = {
    ELF = "wanara",
    GOBLIN = "uslosm",
    HUMAN = "vanod",
    DWARF = "rakas"
  },
  ["DRAB"] = {
    ELF = "elafa",
    GOBLIN = "obmu",
    HUMAN = "duwar",
    DWARF = "bibar"
  },
  ["VISION"] = {
    ELF = "asada",
    GOBLIN = "xÃ¢gu",
    HUMAN = "kisnast",
    DWARF = "nitem"
  },
  ["VISIONARY"] = {
    ELF = "ilaya",
    GOBLIN = "tokla",
    HUMAN = "sekel",
    DWARF = "vanel"
  },
  ["ORACLE"] = {
    ELF = "anetha",
    GOBLIN = "snÃ»n",
    HUMAN = "ledir",
    DWARF = "som"
  },
  ["UTTER"] = {
    ELF = "ipo",
    GOBLIN = "utong",
    HUMAN = "getak",
    DWARF = "gutid"
  },
  ["DECIDE"] = {
    ELF = "thira",
    GOBLIN = "rosmat",
    HUMAN = "secen",
    DWARF = "ros"
  },
  ["DECISIVE"] = {
    ELF = "ralo",
    GOBLIN = "udob",
    HUMAN = "luldÃ¡n",
    DWARF = "sestan"
  },
  ["SPECIAL"] = {
    ELF = "pelina",
    GOBLIN = "bostong",
    HUMAN = "Ã±om",
    DWARF = "ganad"
  },
  ["AUTHOR"] = {
    ELF = "cofari",
    GOBLIN = "ulxe",
    HUMAN = "sorus",
    DWARF = "ardes"
  },
  ["AUTHORITY"] = {
    ELF = "vÃ¨lami",
    GOBLIN = "spÃ¢b",
    HUMAN = "dosheb",
    DWARF = "tobot"
  },
  ["PORTENT"] = {
    ELF = "inala",
    GOBLIN = "ogusp",
    HUMAN = "mudung",
    DWARF = "niral"
  },
  ["MOMENTOUS"] = {
    ELF = "alabe",
    GOBLIN = "zuspoz",
    HUMAN = "gebbis",
    DWARF = "zavaz"
  },
  ["INFALLIBLE"] = {
    ELF = "aciso",
    GOBLIN = "stalkÃ´l",
    HUMAN = "anram",
    DWARF = "tellist"
  },
  ["AMBIGUOUS"] = {
    ELF = "Ã¿aÃ¿ura",
    GOBLIN = "murox",
    HUMAN = "rere",
    DWARF = "umgan"
  },
  ["CURIOUS"] = {
    ELF = "inena",
    GOBLIN = "malla",
    HUMAN = "colli",
    DWARF = "kesham"
  },
  ["OBSCURE"] = {
    ELF = "Ã¿Ã¬nathi",
    GOBLIN = "snun",
    HUMAN = "mobmu",
    DWARF = "azmol"
  },
  ["OBSCENE"] = {
    ELF = "fethene",
    GOBLIN = "utlad",
    HUMAN = "agho",
    DWARF = "thokdeg"
  },
  ["OBSTACLE"] = {
    ELF = "ladino",
    GOBLIN = "sosma",
    HUMAN = "nedun",
    DWARF = "dolok"
  },
  ["VULGAR"] = {
    ELF = "wumamo",
    GOBLIN = "ega",
    HUMAN = "nermum",
    DWARF = "detgash"
  },
  ["OMINOUS"] = {
    ELF = "sathusÃ­",
    GOBLIN = "slus",
    HUMAN = "uthing",
    DWARF = "zocuk"
  },
  ["ISLAND"] = {
    ELF = "elifa",
    GOBLIN = "bungmo",
    HUMAN = "ethra",
    DWARF = "gulnas"
  },
  ["CHURCH"] = {
    ELF = "fiÃ¿opi",
    GOBLIN = "unom",
    HUMAN = "laspar",
    DWARF = "arek"
  },
  ["TEMPLE"] = {
    ELF = "fothi",
    GOBLIN = "spÃ´gmuk",
    HUMAN = "olum",
    DWARF = "rath"
  },
  ["CULT"] = {
    ELF = "roÃ¿ere",
    GOBLIN = "ngobte",
    HUMAN = "gocta",
    DWARF = "ngotÃ»n"
  },
  ["COVEN"] = {
    ELF = "neslane",
    GOBLIN = "kus",
    HUMAN = "kacnu",
    DWARF = "zocol"
  },
  ["SECT"] = {
    ELF = "naletÃ­",
    GOBLIN = "spango",
    HUMAN = "calthath",
    DWARF = "evost"
  },
  ["ORDER GROUP"] = {
    ELF = "feri",
    GOBLIN = "axusp",
    HUMAN = "cika",
    DWARF = "lotol"
  },
  ["CREED"] = {
    ELF = "dÃ©veli",
    GOBLIN = "oxam",
    HUMAN = "alim",
    DWARF = "farash"
  },
  ["COMMUNION"] = {
    ELF = "enÃ¨",
    GOBLIN = "osluk",
    HUMAN = "oÃ±i",
    DWARF = "ruken"
  },
  ["DOCTRINE"] = {
    ELF = "loruca",
    GOBLIN = "osnem",
    HUMAN = "geÃ±o",
    DWARF = "enas"
  },
  ["FAITH"] = {
    ELF = "awa",
    GOBLIN = "usmbaz",
    HUMAN = "kel",
    DWARF = "isul"
  },
  ["DENOMINATION"] = {
    ELF = "ofara",
    GOBLIN = "kas",
    HUMAN = "jath",
    DWARF = "miroth"
  },
  ["TEMPLE HEAD"] = {
    ELF = "odiÃ¿a",
    GOBLIN = "guslen",
    HUMAN = "milo",
    DWARF = "mor"
  },
  ["OCCULT"] = {
    ELF = "neyamo",
    GOBLIN = "slax",
    HUMAN = "othron",
    DWARF = "Ã¤srath"
  },
  ["ORDER CONCEPT"] = {
    ELF = "cadame",
    GOBLIN = "spakmuz",
    HUMAN = "kor",
    DWARF = "shed"
  },
  ["FAITH LOYALTY"] = {
    ELF = "thari",
    GOBLIN = "tastor",
    HUMAN = "cilba",
    DWARF = "tabar"
  },
  ["GUILT"] = {
    ELF = "wirethi",
    GOBLIN = "lostÃ¢",
    HUMAN = "nuc",
    DWARF = "lushÃ»t"
  },
  ["BABY"] = {
    ELF = "cema",
    GOBLIN = "orspusm",
    HUMAN = "badu",
    DWARF = "Ã¥m"
  },
  ["BLEED"] = {
    ELF = "vathe",
    GOBLIN = "stonu",
    HUMAN = "siser",
    DWARF = "sut"
  },
  ["GIRL"] = {
    ELF = "pamata",
    GOBLIN = "ostdu",
    HUMAN = "anba",
    DWARF = "saruth"
  },
  ["BOY"] = {
    ELF = "Ã³nowe",
    GOBLIN = "nux",
    HUMAN = "omo",
    DWARF = "Ã¤rged"
  },
  ["WOMAN"] = {
    ELF = "Ã¿ariwi",
    GOBLIN = "zusmusm",
    HUMAN = "genam",
    DWARF = "aral"
  },
  ["FLAG"] = {
    ELF = "redari",
    GOBLIN = "kunga",
    HUMAN = "githa",
    DWARF = "solon"
  },
  ["BANNER"] = {
    ELF = "nawo",
    GOBLIN = "oslÃª",
    HUMAN = "dilol",
    DWARF = "zulban"
  },
  ["WREATH"] = {
    ELF = "canira",
    GOBLIN = "lasla",
    HUMAN = "iqua",
    DWARF = "stanÃ¯r"
  },
  ["STANDARD FLAG"] = {
    ELF = "falone",
    GOBLIN = "bÃ¶kur",
    HUMAN = "sinur",
    DWARF = "lorbam"
  },
  ["TRUMPET"] = {
    ELF = "palara",
    GOBLIN = "obÃ´",
    HUMAN = "quazo",
    DWARF = "sÃ¥kzul"
  },
  ["GOAL"] = {
    ELF = "ciba",
    GOBLIN = "tudÃ´sp",
    HUMAN = "irol",
    DWARF = "kat"
  },
  ["JAIL"] = {
    ELF = "lezitha",
    GOBLIN = "ax",
    HUMAN = "cudal",
    DWARF = "teskom"
  },
  ["PRISON"] = {
    ELF = "recethi",
    GOBLIN = "zosla",
    HUMAN = "kathroc",
    DWARF = "rÃ¤m"
  },
  ["LIBRARY"] = {
    ELF = "dethara",
    GOBLIN = "ruspdo",
    HUMAN = "adith",
    DWARF = "koshosh"
  },
  ["AVALANCHE"] = {
    ELF = "Ã¿udÃ²",
    GOBLIN = "lonsust",
    HUMAN = "eggu",
    DWARF = "moldath"
  },
  ["STIGMA"] = {
    ELF = "vadi",
    GOBLIN = "spen",
    HUMAN = "zabip",
    DWARF = "Ã»losh"
  },
  ["SLICK"] = {
    ELF = "eyaza",
    GOBLIN = "xosten",
    HUMAN = "ivik",
    DWARF = "kÃºd"
  },
  ["TALK"] = {
    ELF = "mowe",
    GOBLIN = "zosbag",
    HUMAN = "enna",
    DWARF = "masos"
  },
  ["JAILER"] = {
    ELF = "lithate",
    GOBLIN = "ozos",
    HUMAN = "spatÃ±on",
    DWARF = "fastam"
  },
  ["STILL UNMOVING"] = {
    ELF = "aÃ§Ã¨ya",
    GOBLIN = "ola",
    HUMAN = "ar",
    DWARF = "isan"
  },
  ["CALM"] = {
    ELF = "valo",
    GOBLIN = "spet",
    HUMAN = "er",
    DWARF = "betan"
  },
  ["HUSH"] = {
    ELF = "sori",
    GOBLIN = "stut",
    HUMAN = "esprÃ¡",
    DWARF = "thibam"
  },
  ["LACONIC"] = {
    ELF = "elathi",
    GOBLIN = "ostra",
    HUMAN = "lopuk",
    DWARF = "elol"
  },
  ["LULL"] = {
    ELF = "ibo",
    GOBLIN = "gÃ´gust",
    HUMAN = "othla",
    DWARF = "uvar"
  },
  ["MUTE"] = {
    ELF = "emino",
    GOBLIN = "gasnasp",
    HUMAN = "oquoh",
    DWARF = "rul"
  },
  ["NOISELESS"] = {
    ELF = "afa",
    GOBLIN = "toton",
    HUMAN = "kash",
    DWARF = "zaled"
  },
  ["QUIESCENT"] = {
    ELF = "Ãºle",
    GOBLIN = "uspuz",
    HUMAN = "osmah",
    DWARF = "esar"
  },
  ["QUIET"] = {
    ELF = "seni",
    GOBLIN = "slosax",
    HUMAN = "aÃ±a",
    DWARF = "kÃ s"
  },
  ["RETICENT"] = {
    ELF = "tosace",
    GOBLIN = "aspu",
    HUMAN = "shethbah",
    DWARF = "zÃ¬zcun"
  },
  ["SATURNINE"] = {
    ELF = "mokathi",
    GOBLIN = "Ã¶sle",
    HUMAN = "themsol",
    DWARF = "vathem"
  },
  ["SPEECHLESS"] = {
    ELF = "Ã§iri",
    GOBLIN = "stÃ»lul",
    HUMAN = "erdap",
    DWARF = "mÃ¯shak"
  },
  ["TACITURN"] = {
    ELF = "rerÃ©thi",
    GOBLIN = "sodsosm",
    HUMAN = "tethak",
    DWARF = "dubmen"
  },
  ["FORTUNE LUCK"] = {
    ELF = "favane",
    GOBLIN = "snuna",
    HUMAN = "jalew",
    DWARF = "akam"
  },
  ["FORTUNE WEALTH"] = {
    ELF = "fawara",
    GOBLIN = "zangu",
    HUMAN = "bestra",
    DWARF = "osram"
  },
  ["ACCIDENT"] = {
    ELF = "matirÃ¨",
    GOBLIN = "smaxa",
    HUMAN = "kepfu",
    DWARF = "kuthdÃªng"
  },
  ["CIRCUMSTANCE"] = {
    ELF = "thici",
    GOBLIN = "xudlub",
    HUMAN = "speski",
    DWARF = "assar"
  },
  ["CONTINGENT"] = {
    ELF = "lunaba",
    GOBLIN = "Ã»xag",
    HUMAN = "minat",
    DWARF = "shizek"
  },
  ["CONTINGENCY"] = {
    ELF = "toli",
    GOBLIN = "rospgum",
    HUMAN = "kisho",
    DWARF = "mingtuth"
  },
  ["COINCIDENCE"] = {
    ELF = "aÃ¿ifi",
    GOBLIN = "zutul",
    HUMAN = "nani",
    DWARF = "rafum"
  },
  ["FLUKE"] = {
    ELF = "fimaca",
    GOBLIN = "uxum",
    HUMAN = "sulthu",
    DWARF = "omet"
  },
  ["LUCK"] = {
    ELF = "icaye",
    GOBLIN = "losno",
    HUMAN = "ralin",
    DWARF = "merseth"
  },
  ["CERTAIN"] = {
    ELF = "lata",
    GOBLIN = "smospe",
    HUMAN = "ceshshed",
    DWARF = "Ã³s"
  },
  ["UNCERTAIN"] = {
    ELF = "feferi",
    GOBLIN = "oxa",
    HUMAN = "akmol",
    DWARF = "itnet"
  },
  ["FORTUITOUS"] = {
    ELF = "layu",
    GOBLIN = "bubed",
    HUMAN = "daka",
    DWARF = "gÃ¯sstir"
  },
  ["INCIDENTAL"] = {
    ELF = "fucovo",
    GOBLIN = "ustÃ¶sp",
    HUMAN = "alpeth",
    DWARF = "dalem"
  },
  ["AMUSE"] = {
    ELF = "mase",
    GOBLIN = "odsnun",
    HUMAN = "theÃ±i",
    DWARF = "Ã¯dath"
  },
  ["PASTIME"] = {
    ELF = "asibi",
    GOBLIN = "eb",
    HUMAN = "bale",
    DWARF = "gemsit"
  },
  ["DISTRACT ANNOY"] = {
    ELF = "riraci",
    GOBLIN = "nanÃ¥",
    HUMAN = "pesli",
    DWARF = "ashzos"
  },
  ["DISTRACTION GAME"] = {
    ELF = "arola",
    GOBLIN = "Ã´sm",
    HUMAN = "pevit",
    DWARF = "enten"
  },
  ["DIVERSION GAME"] = {
    ELF = "athame",
    GOBLIN = "xono",
    HUMAN = "irsi",
    DWARF = "nomes"
  },
  ["DIVERT DETOUR"] = {
    ELF = "mÃ¬fo",
    GOBLIN = "gorost",
    HUMAN = "sliri",
    DWARF = "birir"
  },
  ["RECREATION GAME"] = {
    ELF = "cipame",
    GOBLIN = "adno",
    HUMAN = "doce",
    DWARF = "kukon"
  },
  ["COMPETE"] = {
    ELF = "iwe",
    GOBLIN = "zex",
    HUMAN = "cadap",
    DWARF = "Ã¢goth"
  },
  ["CONTEST"] = {
    ELF = "ita",
    GOBLIN = "ugu",
    HUMAN = "caslu",
    DWARF = "Ã¡gesh"
  },
  ["MATCH CONTEST"] = {
    ELF = "pare",
    GOBLIN = "bosteb",
    HUMAN = "luth",
    DWARF = "dalzat"
  },
  ["MATCH EQUAL"] = {
    ELF = "limili",
    GOBLIN = "uspra",
    HUMAN = "ala",
    DWARF = "tad"
  },
  ["TOURNAMENT"] = {
    ELF = "dethimi",
    GOBLIN = "zod",
    HUMAN = "riloth",
    DWARF = "mÃ«list"
  },
  ["PLAN"] = {
    ELF = "nemathe",
    GOBLIN = "buru",
    HUMAN = "zapas",
    DWARF = "ison"
  },
  ["SCENARIO"] = {
    ELF = "finÃ¬fa",
    GOBLIN = "smodkod",
    HUMAN = "sufol",
    DWARF = "rokel"
  },
  ["STRATEGY"] = {
    ELF = "tiveyÃ¨",
    GOBLIN = "ngosteb",
    HUMAN = "ormol",
    DWARF = "arceth"
  },
  ["TACTIC"] = {
    ELF = "tiÃ¿ipo",
    GOBLIN = "omab",
    HUMAN = "xaki",
    DWARF = "rimad"
  },
  ["AUTONOMY"] = {
    ELF = "atara",
    GOBLIN = "mong",
    HUMAN = "quistra",
    DWARF = "shigin"
  },
  ["EMANCIPATE"] = {
    ELF = "thimire",
    GOBLIN = "sledsa",
    HUMAN = "quesa",
    DWARF = "kastol"
  },
  ["EXTRICATE"] = {
    ELF = "lasi",
    GOBLIN = "takuk",
    HUMAN = "bushik",
    DWARF = "ruzos"
  },
  ["IMPUNITY"] = {
    ELF = "mothani",
    GOBLIN = "num",
    HUMAN = "gognav",
    DWARF = "sharul"
  },
  ["LIBERATE"] = {
    ELF = "rama",
    GOBLIN = "angos",
    HUMAN = "mapo",
    DWARF = "omtÃ¤l"
  },
  ["LIBERTY"] = {
    ELF = "ari",
    GOBLIN = "spomu",
    HUMAN = "ilda",
    DWARF = "eren"
  },
  ["RELEASE"] = {
    ELF = "adÃ©ma",
    GOBLIN = "smosm",
    HUMAN = "sasir",
    DWARF = "sobÃ¬r"
  },
  ["RELIEVE"] = {
    ELF = "cere",
    GOBLIN = "mole",
    HUMAN = "slada",
    DWARF = "noram"
  },
  ["EVEN"] = {
    ELF = "nila",
    GOBLIN = "kango",
    HUMAN = "dasmir",
    DWARF = "dÃ¨g"
  },
  ["BALANCE"] = {
    ELF = "rame",
    GOBLIN = "olos",
    HUMAN = "zostra",
    DWARF = "neth"
  },
  ["EQUITY"] = {
    ELF = "aline",
    GOBLIN = "eslo",
    HUMAN = "ather",
    DWARF = "okin"
  },
  ["EQUIVALENCE"] = {
    ELF = "elime",
    GOBLIN = "osmo",
    HUMAN = "kedom",
    DWARF = "maskir"
  },
  ["PARITY"] = {
    ELF = "eÃ¿o",
    GOBLIN = "besmor",
    HUMAN = "lega",
    DWARF = "dugal"
  },
  ["STASIS"] = {
    ELF = "moduve",
    GOBLIN = "kastrag",
    HUMAN = "luhmat",
    DWARF = "shagog"
  },
  ["SYMMETRY"] = {
    ELF = "rarami",
    GOBLIN = "urlut",
    HUMAN = "ngekil",
    DWARF = "shazak"
  },
  ["EQUAL"] = {
    ELF = "laco",
    GOBLIN = "xÃ»ngu",
    HUMAN = "emoth",
    DWARF = "tinÃ¶th"
  },
  ["HARMONY"] = {
    ELF = "oyomo",
    GOBLIN = "Ã¤lo",
    HUMAN = "ebir",
    DWARF = "thir"
  },
  ["NEUTRALIZE"] = {
    ELF = "tithefa",
    GOBLIN = "ospsÃ¢s",
    HUMAN = "quice",
    DWARF = "necak"
  },
  ["NEUTRAL"] = {
    ELF = "rise",
    GOBLIN = "oxtu",
    HUMAN = "quabu",
    DWARF = "ital"
  },
  ["STABLE UNCHANGING"] = {
    ELF = "uyane",
    GOBLIN = "snulut",
    HUMAN = "manba",
    DWARF = "nulral"
  },
  ["LULL MISLEAD"] = {
    ELF = "civeri",
    GOBLIN = "suxut",
    HUMAN = "toquem",
    DWARF = "Ã¬nal"
  },
  ["DOUR"] = {
    ELF = "vafo",
    GOBLIN = "olok",
    HUMAN = "wala",
    DWARF = "gomÃ³m"
  },
  ["GLOOM"] = {
    ELF = "vama",
    GOBLIN = "mado",
    HUMAN = "puwog",
    DWARF = "vumshar"
  },
  ["SEVERE"] = {
    ELF = "febi",
    GOBLIN = "obngut",
    HUMAN = "uthal",
    DWARF = "borlon"
  },
  ["GLUM"] = {
    ELF = "lethathi",
    GOBLIN = "asub",
    HUMAN = "dolra",
    DWARF = "ngobol"
  },
  ["IMAGE"] = {
    ELF = "ilami",
    GOBLIN = "nguslosp",
    HUMAN = "stran",
    DWARF = "gireth"
  },
  ["SHRINE"] = {
    ELF = "dama",
    GOBLIN = "stodrus",
    HUMAN = "lipul",
    DWARF = "okun"
  },
  ["SANCTUARY"] = {
    ELF = "ralimi",
    GOBLIN = "usper",
    HUMAN = "dari",
    DWARF = "rovol"
  },
  ["MONASTERY"] = {
    ELF = "iritha",
    GOBLIN = "spol",
    HUMAN = "vusdom",
    DWARF = "thulom"
  },
  ["CONVENT"] = {
    ELF = "rithini",
    GOBLIN = "mÃ´sp",
    HUMAN = "ellum",
    DWARF = "kanzud"
  },
  ["CATHEDRAL"] = {
    ELF = "erane",
    GOBLIN = "ozsosm",
    HUMAN = "kaslun",
    DWARF = "lÃ²rÃ¥m"
  },
  ["CHAPEL"] = {
    ELF = "alitha",
    GOBLIN = "rugbun",
    HUMAN = "gaval",
    DWARF = "rosat"
  },
  ["SANCTUM"] = {
    ELF = "athave",
    GOBLIN = "zong",
    HUMAN = "tomca",
    DWARF = "ottem"
  },
  ["INFERNO"] = {
    ELF = "radavi",
    GOBLIN = "snok",
    HUMAN = "thrathnu",
    DWARF = "duthtish"
  },
  ["CONFLAGRATION"] = {
    ELF = "bathÃ³re",
    GOBLIN = "spogu",
    HUMAN = "othral",
    DWARF = "thestkig"
  },
  ["FLARE"] = {
    ELF = "lirina",
    GOBLIN = "lusnub",
    HUMAN = "akkar",
    DWARF = "thabost"
  },
  ["HEAT"] = {
    ELF = "thasa",
    GOBLIN = "ronux",
    HUMAN = "kara",
    DWARF = "vÃºsh"
  },
  ["SAND"] = {
    ELF = "polefa",
    GOBLIN = "anga",
    HUMAN = "zar",
    DWARF = "cuggÃ¡n"
  },
  ["PILLAR"] = {
    ELF = "Ã­cati",
    GOBLIN = "smomku",
    HUMAN = "kanil",
    DWARF = "obok"
  },
  ["COLUMN"] = {
    ELF = "esaca",
    GOBLIN = "rokub",
    HUMAN = "opra",
    DWARF = "muthir"
  },
  ["ARCH NOUN"] = {
    ELF = "fisÃº",
    GOBLIN = "rusmu",
    HUMAN = "ulco",
    DWARF = "rovod"
  },
  ["GROTTO"] = {
    ELF = "dimati",
    GOBLIN = "nos",
    HUMAN = "gasin",
    DWARF = "uzar"
  },
  ["CAVERN"] = {
    ELF = "nunÃ²re",
    GOBLIN = "aspÃ¢d",
    HUMAN = "rushan",
    DWARF = "kor"
  },
  ["DEPTH"] = {
    ELF = "cuthabe",
    GOBLIN = "gened",
    HUMAN = "siga",
    DWARF = "amas"
  },
  ["SHADE"] = {
    ELF = "fere",
    GOBLIN = "ozran",
    HUMAN = "gorbe",
    DWARF = "ashmÃ´n"
  },
  ["VEIL"] = {
    ELF = "fiso",
    GOBLIN = "tongmul",
    HUMAN = "naquuv",
    DWARF = "bisek"
  },
  ["RELIC"] = {
    ELF = "omoka",
    GOBLIN = "snuk",
    HUMAN = "othdo",
    DWARF = "zaneg"
  },
  ["UMBRA"] = {
    ELF = "iquila",
    GOBLIN = "zospu",
    HUMAN = "omsos",
    DWARF = "gÃ³smer"
  },
  ["PHANTOM"] = {
    ELF = "vilela",
    GOBLIN = "kung",
    HUMAN = "warosp",
    DWARF = "zimesh"
  },
  ["MURK"] = {
    ELF = "meli",
    GOBLIN = "ebrÃ¥",
    HUMAN = "sedme",
    DWARF = "bothon"
  },
  ["FAINT INTENSITY"] = {
    ELF = "acÃ­",
    GOBLIN = "Ãªl",
    HUMAN = "saquo",
    DWARF = "losis"
  },
  ["FAINT VERB"] = {
    ELF = "webana",
    GOBLIN = "zumu",
    HUMAN = "ohu",
    DWARF = "ildom"
  },
  ["SOMBER"] = {
    ELF = "Ã¬fomi",
    GOBLIN = "tar",
    HUMAN = "saning",
    DWARF = "azuz"
  },
  ["TENEBROUS"] = {
    ELF = "thadaro",
    GOBLIN = "bozur",
    HUMAN = "geso",
    DWARF = "golast"
  },
  ["MOROSE"] = {
    ELF = "wamo",
    GOBLIN = "ulom",
    HUMAN = "slurac",
    DWARF = "ednÃ d"
  },
  ["LOVER"] = {
    ELF = "nelime",
    GOBLIN = "ruspkes",
    HUMAN = "ano",
    DWARF = "evon"
  },
  ["BELOVED"] = {
    ELF = "icamo",
    GOBLIN = "oxu",
    HUMAN = "jomsa",
    DWARF = "arom"
  },
  ["ESCORT"] = {
    ELF = "rala",
    GOBLIN = "astu",
    HUMAN = "thrut",
    DWARF = "ninur"
  },
  ["SUITOR"] = {
    ELF = "riramo",
    GOBLIN = "omzust",
    HUMAN = "iÃ±i",
    DWARF = "conngim"
  },
  ["PUNGENT"] = {
    ELF = "vofa",
    GOBLIN = "ngurda",
    HUMAN = "wakox",
    DWARF = "fongbez"
  },
  ["MUSTY"] = {
    ELF = "mocena",
    GOBLIN = "slud",
    HUMAN = "slemar",
    DWARF = "arrug"
  },
  ["INFECT"] = {
    ELF = "vimaÃ¿i",
    GOBLIN = "snulmo",
    HUMAN = "fek",
    DWARF = "avÃ»sh"
  },
  ["LESION"] = {
    ELF = "suthe",
    GOBLIN = "uspo",
    HUMAN = "goce",
    DWARF = "rimÃ­s"
  },
  ["AFFLICT"] = {
    ELF = "eca",
    GOBLIN = "smestre",
    HUMAN = "doge",
    DWARF = "thokit"
  },
  ["ACHE"] = {
    ELF = "balane",
    GOBLIN = "mÃ´klo",
    HUMAN = "kitew",
    DWARF = "agseth"
  },
  ["EPIDEMIC"] = {
    ELF = "fisifo",
    GOBLIN = "nastu",
    HUMAN = "spotug",
    DWARF = "sharast"
  },
  ["FIGHT"] = {
    ELF = "uri",
    GOBLIN = "asnu",
    HUMAN = "usel",
    DWARF = "bardum"
  },
  ["SCUFFLE"] = {
    ELF = "thethe",
    GOBLIN = "rukam",
    HUMAN = "ngosp",
    DWARF = "givel"
  },
  ["YAWN"] = {
    ELF = "eya",
    GOBLIN = "rÃ¶snus",
    HUMAN = "otnge",
    DWARF = "Ã¥m"
  },
  ["ACTION"] = {
    ELF = "nÃ¨Ã¿Ã¬",
    GOBLIN = "odlug",
    HUMAN = "ibon",
    DWARF = "nikot"
  },
  ["ASSAULT"] = {
    ELF = "irafe",
    GOBLIN = "kÃ¶k",
    HUMAN = "okgush",
    DWARF = "arist"
  },
  ["CARNAL"] = {
    ELF = "lÃ²ni",
    GOBLIN = "unzos",
    HUMAN = "elloz",
    DWARF = "sheced"
  },
  ["STRIFE"] = {
    ELF = "nawiri",
    GOBLIN = "tospas",
    HUMAN = "lic",
    DWARF = "stin"
  },
  ["COMBAT"] = {
    ELF = "moÃ¿ira",
    GOBLIN = "nur",
    HUMAN = "thec",
    DWARF = "zoluth"
  },
  ["CITADEL"] = {
    ELF = "ciniro",
    GOBLIN = "kunur",
    HUMAN = "sathar",
    DWARF = "mestthos"
  },
  ["CITY"] = {
    ELF = "neleÃ¿e",
    GOBLIN = "snog",
    HUMAN = "eno",
    DWARF = "ineth"
  },
  ["TOWN"] = {
    ELF = "irive",
    GOBLIN = "kabu",
    HUMAN = "ricgo",
    DWARF = "amost"
  },
  ["VILLAGE"] = {
    ELF = "enathi",
    GOBLIN = "masp",
    HUMAN = "ugan",
    DWARF = "oklit"
  },
  ["MANOR"] = {
    ELF = "aslefa",
    GOBLIN = "smusat",
    HUMAN = "mekgos",
    DWARF = "deduk"
  },
  ["MANSION"] = {
    ELF = "deri",
    GOBLIN = "odux",
    HUMAN = "moto",
    DWARF = "mÃ»thkat"
  },
  ["PALACE"] = {
    ELF = "silera",
    GOBLIN = "mosp",
    HUMAN = "belza",
    DWARF = "kosoth"
  },
  ["COTTAGE"] = {
    ELF = "roce",
    GOBLIN = "Ã¤g",
    HUMAN = "esu",
    DWARF = "Ã®gbit"
  },
  ["SHACK"] = {
    ELF = "ethabo",
    GOBLIN = "kareb",
    HUMAN = "dak",
    DWARF = "oshgÃ¢t"
  },
  ["HUT"] = {
    ELF = "pepana",
    GOBLIN = "uxuz",
    HUMAN = "paru",
    DWARF = "tazuk"
  },
  ["HOVEL"] = {
    ELF = "etewo",
    GOBLIN = "xosong",
    HUMAN = "shukbu",
    DWARF = "imbit"
  },
  ["BASTION"] = {
    ELF = "quemera",
    GOBLIN = "sasal",
    HUMAN = "shodec",
    DWARF = "bÃ«rÃ»l"
  },
  ["FURNACE"] = {
    ELF = "lethari",
    GOBLIN = "usmza",
    HUMAN = "nganiz",
    DWARF = "sarvesh"
  },
  ["ANVIL"] = {
    ELF = "othala",
    GOBLIN = "umas",
    HUMAN = "utdar",
    DWARF = "zuntÃ®r"
  },
  ["BRIDGE"] = {
    ELF = "valÃ³na",
    GOBLIN = "romnu",
    HUMAN = "ori",
    DWARF = "sazir"
  },
  ["SAFE"] = {
    ELF = "eci",
    GOBLIN = "uspung",
    HUMAN = "icen",
    DWARF = "ekast"
  },
  ["GOAD"] = {
    ELF = "rathe",
    GOBLIN = "asesm",
    HUMAN = "osmul",
    DWARF = "desgir"
  },
  ["MACHINE"] = {
    ELF = "faci",
    GOBLIN = "osmust",
    HUMAN = "tumwist",
    DWARF = "stÃ¢kud"
  },
  ["FLAY"] = {
    ELF = "teca",
    GOBLIN = "zus",
    HUMAN = "kigok",
    DWARF = "gonggash"
  },
  ["OIL"] = {
    ELF = "Ã¿ivu",
    GOBLIN = "smatspo",
    HUMAN = "konli",
    DWARF = "uzol"
  },
  ["SUICIDE"] = {
    ELF = "parida",
    GOBLIN = "slexu",
    HUMAN = "kur",
    DWARF = "moshnÃºn"
  },
  ["MARBLE BALL"] = {
    ELF = "Ã¨ri",
    GOBLIN = "Ã¥bduz",
    HUMAN = "pamud",
    DWARF = "urir"
  },
  ["BAIT"] = {
    ELF = "eyÃ³",
    GOBLIN = "zestto",
    HUMAN = "edquek",
    DWARF = "geshak"
  },
  ["LURE"] = {
    ELF = "lanebe",
    GOBLIN = "ser",
    HUMAN = "kixi",
    DWARF = "lektad"
  },
  ["REWARD"] = {
    ELF = "rethu",
    GOBLIN = "es",
    HUMAN = "rakel",
    DWARF = "akir"
  },
  ["WARD"] = {
    ELF = "semabe",
    GOBLIN = "duzob",
    HUMAN = "kawe",
    DWARF = "zalÃ¬s"
  },
  ["PRICE"] = {
    ELF = "ica",
    GOBLIN = "uspslÃ´l",
    HUMAN = "owba",
    DWARF = "teshkad"
  },
  ["PRINCE"] = {
    ELF = "ithiri",
    GOBLIN = "ngos",
    HUMAN = "stredac",
    DWARF = "kudust"
  },
  ["PRINCESS"] = {
    ELF = "lothena",
    GOBLIN = "rasm",
    HUMAN = "arul",
    DWARF = "sastres"
  },
  ["TEMPT"] = {
    ELF = "Ã¨Ã¿e",
    GOBLIN = "ukÃ¶",
    HUMAN = "riÃ±ih",
    DWARF = "becor"
  },
  ["SPURN"] = {
    ELF = "larota",
    GOBLIN = "zusto",
    HUMAN = "saja",
    DWARF = "nobÃ¶t"
  },
  ["SCORN"] = {
    ELF = "nefethi",
    GOBLIN = "kaslusp",
    HUMAN = "mitstu",
    DWARF = "tokthat"
  },
  ["CONTEMPT"] = {
    ELF = "carima",
    GOBLIN = "stras",
    HUMAN = "sopstu",
    DWARF = "gishgil"
  },
  ["AFFECTION"] = {
    ELF = "papewa",
    GOBLIN = "kusnu",
    HUMAN = "elu",
    DWARF = "lÃ¢ndar"
  },
  ["COMPASSION"] = {
    ELF = "eleni",
    GOBLIN = "usku",
    HUMAN = "unpa",
    DWARF = "karas"
  },
  ["SACRIFICE"] = {
    ELF = "ficeri",
    GOBLIN = "ungel",
    HUMAN = "mido",
    DWARF = "etom"
  },
  ["CHARITY"] = {
    ELF = "tethe",
    GOBLIN = "okluk",
    HUMAN = "bethri",
    DWARF = "thomal"
  },
  ["CHERISH"] = {
    ELF = "Ã§Ã²me",
    GOBLIN = "komu",
    HUMAN = "isha",
    DWARF = "emad"
  },
  ["TRAMPLE"] = {
    ELF = "talefi",
    GOBLIN = "ngusa",
    HUMAN = "oxa",
    DWARF = "tangath"
  },
  ["MALICE"] = {
    ELF = "anaro",
    GOBLIN = "xuspgas",
    HUMAN = "spuxi",
    DWARF = "ezost"
  },
  ["HATRED"] = {
    ELF = "esathi",
    GOBLIN = "snamoz",
    HUMAN = "imcor",
    DWARF = "vath"
  },
  ["SPITE"] = {
    ELF = "thufi",
    GOBLIN = "sletbu",
    HUMAN = "mevus",
    DWARF = "zakgol"
  },
  ["SHORE"] = {
    ELF = "thilÃ¬ri",
    GOBLIN = "omus",
    HUMAN = "eslo",
    DWARF = "stibmer"
  },
  ["BEACH"] = {
    ELF = "rofa",
    GOBLIN = "stasno",
    HUMAN = "thefin",
    DWARF = "mÃ¬shos"
  },
  ["COAST"] = {
    ELF = "conibo",
    GOBLIN = "asngek",
    HUMAN = "aco",
    DWARF = "teling"
  },
  ["INSECT"] = {
    ELF = "themita",
    GOBLIN = "basusm",
    HUMAN = "esmma",
    DWARF = "lased"
  },
  ["BUG"] = {
    ELF = "fotha",
    GOBLIN = "dongdu",
    HUMAN = "zusmo",
    DWARF = "rintor"
  },
  ["CRITTER"] = {
    ELF = "aÃ¿e",
    GOBLIN = "spostoz",
    HUMAN = "nikom",
    DWARF = "Ã®stlig"
  },
  ["BRUTE"] = {
    ELF = "iÃ¿ami",
    GOBLIN = "entust",
    HUMAN = "mogsut",
    DWARF = "tÃ®rdug"
  },
  ["PET"] = {
    ELF = "querete",
    GOBLIN = "amro",
    HUMAN = "pathril",
    DWARF = "bab"
  },
  ["BARBARIAN"] = {
    ELF = "rÃ¨fa",
    GOBLIN = "zursmu",
    HUMAN = "rorte",
    DWARF = "stingbol"
  },
  ["HARSH"] = {
    ELF = "fefÃ©fÃ­",
    GOBLIN = "unsnuk",
    HUMAN = "aksu",
    DWARF = "gethust"
  },
  ["PRISTINE"] = {
    ELF = "liquena",
    GOBLIN = "bÃ´nes",
    HUMAN = "bel",
    DWARF = "maram"
  },
  ["FEROCITY"] = {
    ELF = "lefu",
    GOBLIN = "tast",
    HUMAN = "kerleb",
    DWARF = "nidÃ²st"
  },
  ["BARBARITY"] = {
    ELF = "metava",
    GOBLIN = "ber",
    HUMAN = "rithreh",
    DWARF = "bashnom"
  },
  ["FERAL"] = {
    ELF = "oÃ¿ifÃ³",
    GOBLIN = "domo",
    HUMAN = "behgon",
    DWARF = "ekzong"
  },
  ["FURY"] = {
    ELF = "fivi",
    GOBLIN = "lakÃ«",
    HUMAN = "ngira",
    DWARF = "thusest"
  },
  ["RUTHLESS"] = {
    ELF = "rafovÃ¬",
    GOBLIN = "ozud",
    HUMAN = "paboz",
    DWARF = "bocash"
  },
  ["GORE NOUN"] = {
    ELF = "wive",
    GOBLIN = "unÃ¢m",
    HUMAN = "gistrib",
    DWARF = "dedros"
  },
  ["CHAMPION"] = {
    ELF = "atafo",
    GOBLIN = "umal",
    HUMAN = "zilar",
    DWARF = "akur"
  },
  ["VIRTUE"] = {
    ELF = "lathoce",
    GOBLIN = "ulug",
    HUMAN = "otu",
    DWARF = "Ã®cum"
  },
  ["SCANDAL"] = {
    ELF = "natha",
    GOBLIN = "smunet",
    HUMAN = "bakki",
    DWARF = "etvuth"
  },
  ["APOGEE"] = {
    ELF = "leme",
    GOBLIN = "ngonu",
    HUMAN = "iwa",
    DWARF = "tÃ¶mud"
  },
  ["SPIRE"] = {
    ELF = "necere",
    GOBLIN = "mÃ«zspog",
    HUMAN = "papos",
    DWARF = "datur"
  },
  ["SPIRAL"] = {
    ELF = "ireri",
    GOBLIN = "studam",
    HUMAN = "pictham",
    DWARF = "tishis"
  },
  ["CLIMAX"] = {
    ELF = "wulema",
    GOBLIN = "moguk",
    HUMAN = "serid",
    DWARF = "lir"
  },
  ["CLIMATE"] = {
    ELF = "eslo",
    GOBLIN = "lang",
    HUMAN = "quinbor",
    DWARF = "darÃ¹d"
  },
  ["WEATHER"] = {
    ELF = "dafo",
    GOBLIN = "strobnod",
    HUMAN = "seÃ±am",
    DWARF = "nugreth"
  },
  ["CREST"] = {
    ELF = "thami",
    GOBLIN = "ubspu",
    HUMAN = "pirni",
    DWARF = "zim"
  },
  ["CULMINATE"] = {
    ELF = "Ã²ne",
    GOBLIN = "koro",
    HUMAN = "ospram",
    DWARF = "avum"
  },
  ["CUSP"] = {
    ELF = "siraya",
    GOBLIN = "suxo",
    HUMAN = "kopka",
    DWARF = "ishash"
  },
  ["MOST"] = {
    ELF = "vicÃ¬",
    GOBLIN = "nusm",
    HUMAN = "dom",
    DWARF = "tel"
  },
  ["PEAK"] = {
    ELF = "erena",
    GOBLIN = "smustum",
    HUMAN = "uquur",
    DWARF = "ilrom"
  },
  ["BLUNT"] = {
    ELF = "thiruri",
    GOBLIN = "ulxa",
    HUMAN = "honu",
    DWARF = "unÃ¢l"
  },
  ["ROOF"] = {
    ELF = "Ã¨fa",
    GOBLIN = "lud",
    HUMAN = "fatÃ¡b",
    DWARF = "cilob"
  },
  ["CEILING"] = {
    ELF = "afo",
    GOBLIN = "berut",
    HUMAN = "anri",
    DWARF = "Ã¯ngiz"
  },
  ["FLOOR"] = {
    ELF = "mere",
    GOBLIN = "ublu",
    HUMAN = "dolak",
    DWARF = "dakost"
  },
  ["SUMMIT"] = {
    ELF = "weneve",
    GOBLIN = "bamud",
    HUMAN = "suril",
    DWARF = "kobel"
  },
  ["TIP"] = {
    ELF = "suda",
    GOBLIN = "uled",
    HUMAN = "mec",
    DWARF = "sheshek"
  },
  ["TOP"] = {
    ELF = "athathi",
    GOBLIN = "oxno",
    HUMAN = "acal",
    DWARF = "tolis"
  },
  ["BOTTOM"] = {
    ELF = "befale",
    GOBLIN = "odsnÃªn",
    HUMAN = "tuthu",
    DWARF = "gothum"
  },
  ["SIDE"] = {
    ELF = "imu",
    GOBLIN = "negon",
    HUMAN = "ibid",
    DWARF = "adek"
  },
  ["ZENITH"] = {
    ELF = "cadedi",
    GOBLIN = "dat",
    HUMAN = "ata",
    DWARF = "ibel"
  },
  ["FLANK VERB"] = {
    ELF = "tala",
    GOBLIN = "spodsta",
    HUMAN = "ic",
    DWARF = "lesast"
  },
  ["PASS MOUNTAIN"] = {
    ELF = "nelo",
    GOBLIN = "rorngal",
    HUMAN = "stren",
    DWARF = "Ã©tol"
  },
  ["PASS VERB"] = {
    ELF = "rane",
    GOBLIN = "Ã¶xo",
    HUMAN = "duko",
    DWARF = "adas"
  },
  ["PASSAGE"] = {
    ELF = "vinÃ­thÃ²",
    GOBLIN = "sÃ¢sm",
    HUMAN = "ehil",
    DWARF = "custith"
  },
  ["CORRIDOR"] = {
    ELF = "rolÃ³",
    GOBLIN = "zadkel",
    HUMAN = "rura",
    DWARF = "minkot"
  },
  ["HALL"] = {
    ELF = "pani",
    GOBLIN = "ngug",
    HUMAN = "gatshi",
    DWARF = "Ã®ton"
  },
  ["GALLERY"] = {
    ELF = "cimi",
    GOBLIN = "ngasmspo",
    HUMAN = "ojÃ¡",
    DWARF = "sholÃ¨b"
  },
  ["GALLEY"] = {
    ELF = "caÃ¿ilu",
    GOBLIN = "uzgob",
    HUMAN = "dem",
    DWARF = "degÃ«l"
  },
  ["ARENA"] = {
    ELF = "thadi",
    GOBLIN = "sponsmÃ¶st",
    HUMAN = "lomam",
    DWARF = "uvash"
  },
  ["ARMORY"] = {
    ELF = "darame",
    GOBLIN = "lumab",
    HUMAN = "namar",
    DWARF = "kumil"
  },
  ["ASSEMBLE"] = {
    ELF = "wemathÃ¨",
    GOBLIN = "ngod",
    HUMAN = "corust",
    DWARF = "fidgam"
  },
  ["MEET"] = {
    ELF = "awiÃ¿o",
    GOBLIN = "ugar",
    HUMAN = "jamas",
    DWARF = "lar"
  },
  ["THEATER"] = {
    ELF = "Ã³ne",
    GOBLIN = "zuro",
    HUMAN = "meben",
    DWARF = "stinthÃ¤d"
  },
  ["ENTRANCE"] = {
    ELF = "mona",
    GOBLIN = "strÃ»b",
    HUMAN = "simin",
    DWARF = "kemsor"
  },
  ["EXIT"] = {
    ELF = "quabifÃ©",
    GOBLIN = "osnor",
    HUMAN = "suwu",
    DWARF = "onrel"
  },
  ["ENTRY"] = {
    ELF = "eco",
    GOBLIN = "spÃ¢spo",
    HUMAN = "neni",
    DWARF = "sefol"
  },
  ["VESTIBULE"] = {
    ELF = "amÃ¬",
    GOBLIN = "ukÃ¥",
    HUMAN = "strohe",
    DWARF = "edzul"
  },
  ["FROST"] = {
    ELF = "seyecÃ©",
    GOBLIN = "snebgo",
    HUMAN = "tirin",
    DWARF = "nisgak"
  },
  ["FEVER"] = {
    ELF = "biÃ§athi",
    GOBLIN = "nunno",
    HUMAN = "okol",
    DWARF = "dotir"
  },
  ["HUMID"] = {
    ELF = "eslefa",
    GOBLIN = "spang",
    HUMAN = "ussam",
    DWARF = "kÃ lreth"
  },
  ["HUMOR"] = {
    ELF = "kavena",
    GOBLIN = "strurku",
    HUMAN = "belom",
    DWARF = "alek"
  },
  ["COMEDY"] = {
    ELF = "idaba",
    GOBLIN = "guz",
    HUMAN = "sithe",
    DWARF = "resÃ­l"
  },
  ["SIZZLE"] = {
    ELF = "ofi",
    GOBLIN = "nosmu",
    HUMAN = "anstrid",
    DWARF = "umstiz"
  },
  ["SWELTER"] = {
    ELF = "totÃ²",
    GOBLIN = "sulo",
    HUMAN = "rulu",
    DWARF = "kÃªshshak"
  },
  ["WARM"] = {
    ELF = "lawe",
    GOBLIN = "obraz",
    HUMAN = "tul",
    DWARF = "sirab"
  },
  ["TORRID"] = {
    ELF = "icu",
    GOBLIN = "oslol",
    HUMAN = "ushnil",
    DWARF = "shaketh"
  },
  ["ACRID"] = {
    ELF = "rela",
    GOBLIN = "lÃ»spuz",
    HUMAN = "slinam",
    DWARF = "tatek"
  },
  ["DALE"] = {
    ELF = "Ã¨tile",
    GOBLIN = "amlÃ»",
    HUMAN = "nihde",
    DWARF = "isos"
  },
  ["DELL"] = {
    ELF = "irene",
    GOBLIN = "kuspmosp",
    HUMAN = "lÃ¡lcil",
    DWARF = "ocÃ®g"
  },
  ["GLADE"] = {
    ELF = "rifafa",
    GOBLIN = "oslÃª",
    HUMAN = "shama",
    DWARF = "atzul"
  },
  ["VALE"] = {
    ELF = "lafÃ³",
    GOBLIN = "ngud",
    HUMAN = "thola",
    DWARF = "sebsÃºr"
  },
  ["BASIN"] = {
    ELF = "iyathi",
    GOBLIN = "abusp",
    HUMAN = "rulak",
    DWARF = "odom"
  },
  ["BOWL"] = {
    ELF = "mefa",
    GOBLIN = "xal",
    HUMAN = "baÃ±ec",
    DWARF = "arust"
  },
  ["CAVITY"] = {
    ELF = "larore",
    GOBLIN = "struku",
    HUMAN = "ulum",
    DWARF = "gÃ¶tom"
  },
  ["CRATER"] = {
    ELF = "ocina",
    GOBLIN = "Ã»smÃ»ng",
    HUMAN = "urwa",
    DWARF = "sulus"
  },
  ["DEN"] = {
    ELF = "ecu",
    GOBLIN = "xolang",
    HUMAN = "mogem",
    DWARF = "lensham"
  },
  ["DENT"] = {
    ELF = "mothida",
    GOBLIN = "saslu",
    HUMAN = "dof",
    DWARF = "geb"
  },
  ["DEPRESS SAD"] = {
    ELF = "eyuca",
    GOBLIN = "ostest",
    HUMAN = "bowu",
    DWARF = "ozon"
  },
  ["DEPRESSION LOW"] = {
    ELF = "iquisi",
    GOBLIN = "tomo",
    HUMAN = "melbe",
    DWARF = "ngegdol"
  },
  ["DIMPLE"] = {
    ELF = "thace",
    GOBLIN = "nor",
    HUMAN = "lapip",
    DWARF = "storlut"
  },
  ["DIP"] = {
    ELF = "icitha",
    GOBLIN = "spamo",
    HUMAN = "irne",
    DWARF = "bekar"
  },
  ["DISH"] = {
    ELF = "thilama",
    GOBLIN = "ubu",
    HUMAN = "ushcen",
    DWARF = "gan"
  },
  ["EXCAVATE"] = {
    ELF = "inÃ³",
    GOBLIN = "dudspung",
    HUMAN = "menung",
    DWARF = "zamnuth"
  },
  ["GROOVE"] = {
    ELF = "racalu",
    GOBLIN = "loxsnosm",
    HUMAN = "nacu",
    DWARF = "edtÃ»l"
  },
  ["GULF SEA"] = {
    ELF = "emÃ¬ma",
    GOBLIN = "Ã¢t",
    HUMAN = "ulde",
    DWARF = "nolÃªth"
  },
  ["GULF PIT"] = {
    ELF = "efara",
    GOBLIN = "nug",
    HUMAN = "rono",
    DWARF = "thabum"
  },
  ["GULF DISTANCE"] = {
    ELF = "aku",
    GOBLIN = "stulu",
    HUMAN = "aggung",
    DWARF = "astod"
  },
  ["DISTANCE"] = {
    ELF = "cifa",
    GOBLIN = "mam",
    HUMAN = "bedo",
    DWARF = "ruthÃ¶sh"
  },
  ["NOTCH"] = {
    ELF = "niya",
    GOBLIN = "nozut",
    HUMAN = "amec",
    DWARF = "lisat"
  },
  ["SAG"] = {
    ELF = "araci",
    GOBLIN = "smust",
    HUMAN = "bomu",
    DWARF = "zagug"
  },
  ["SCOOP"] = {
    ELF = "narayi",
    GOBLIN = "uspa",
    HUMAN = "kunod",
    DWARF = "gudas"
  },
  ["SOCKET"] = {
    ELF = "nececa",
    GOBLIN = "usma",
    HUMAN = "inspuz",
    DWARF = "sesh"
  },
  ["TROUGH"] = {
    ELF = "eÃ¿otha",
    GOBLIN = "ngadu",
    HUMAN = "daseb",
    DWARF = "oshÃ©b"
  },
  ["VALLEY"] = {
    ELF = "disa",
    GOBLIN = "smÃ¶xog",
    HUMAN = "wom",
    DWARF = "olil"
  },
  ["FENCE"] = {
    ELF = "lero",
    GOBLIN = "ama",
    HUMAN = "iguk",
    DWARF = "ustuth"
  },
  ["BARRICADE"] = {
    ELF = "iwa",
    GOBLIN = "uros",
    HUMAN = "gosath",
    DWARF = "tholtig"
  },
  ["BLOCKADE"] = {
    ELF = "yathine",
    GOBLIN = "slos",
    HUMAN = "sothbod",
    DWARF = "medtob"
  },
  ["BOARD PLANK"] = {
    ELF = "bathiti",
    GOBLIN = "lÃ¤go",
    HUMAN = "adu",
    DWARF = "asob"
  },
  ["BOARD GET ON"] = {
    ELF = "celi",
    GOBLIN = "slongus",
    HUMAN = "sagmo",
    DWARF = "gÃ¥kÃ¯z"
  },
  ["PLANK"] = {
    ELF = "thiva",
    GOBLIN = "xut",
    HUMAN = "bini",
    DWARF = "shem"
  },
  ["DEFEND"] = {
    ELF = "apalÃ¬",
    GOBLIN = "stexusm",
    HUMAN = "joddo",
    DWARF = "nadak"
  },
  ["DEFENSE"] = {
    ELF = "obeni",
    GOBLIN = "oslox",
    HUMAN = "talde",
    DWARF = "nirmek"
  },
  ["DIKE"] = {
    ELF = "quaba",
    GOBLIN = "mog",
    HUMAN = "tunul",
    DWARF = "imush"
  },
  ["PALISADE"] = {
    ELF = "oyoli",
    GOBLIN = "ngospur",
    HUMAN = "Ã¡wlist",
    DWARF = "kogsak"
  },
  ["POST"] = {
    ELF = "thawathi",
    GOBLIN = "ngoru",
    HUMAN = "jol",
    DWARF = "Ã¯teb"
  },
  ["RAMPART"] = {
    ELF = "icamÃ­",
    GOBLIN = "stangu",
    HUMAN = "rirdest",
    DWARF = "dÃ®shmab"
  },
  ["STAKE"] = {
    ELF = "naca",
    GOBLIN = "adu",
    HUMAN = "kopoh",
    DWARF = "atÃ®s"
  },
  ["STOP"] = {
    ELF = "caÃ¿i",
    GOBLIN = "al",
    HUMAN = "kiros",
    DWARF = "tÃ´sed"
  },
  ["STOCKADE"] = {
    ELF = "mawate",
    GOBLIN = "slostest",
    HUMAN = "katslet",
    DWARF = "kikrost"
  },
  ["ABYSS"] = {
    ELF = "ayanu",
    GOBLIN = "spos",
    HUMAN = "nomar",
    DWARF = "ngalÃ¡k"
  },
  ["CHASM"] = {
    ELF = "nimi",
    GOBLIN = "smatru",
    HUMAN = "ustres",
    DWARF = "takÃ¹th"
  },
  ["CREVICE"] = {
    ELF = "tofÃ¬",
    GOBLIN = "Ã«sru",
    HUMAN = "utesh",
    DWARF = "nunÃ¹r"
  },
  ["RIFT"] = {
    ELF = "moma",
    GOBLIN = "stoslug",
    HUMAN = "xim",
    DWARF = "vukrig"
  },
  ["FISSURE"] = {
    ELF = "buna",
    GOBLIN = "tosmstong",
    HUMAN = "ishes",
    DWARF = "rerras"
  },
  ["UNDER"] = {
    ELF = "tari",
    GOBLIN = "sumspa",
    HUMAN = "ngir",
    DWARF = "arÃ´l"
  },
  ["ABYSMAL"] = {
    ELF = "Ã¿upa",
    GOBLIN = "roslÃ¶",
    HUMAN = "usca",
    DWARF = "sosas"
  },
  ["SUBMERGE"] = {
    ELF = "tape",
    GOBLIN = "tomsu",
    HUMAN = "nohus",
    DWARF = "rÃ»l"
  },
  ["CYCLONE"] = {
    ELF = "quico",
    GOBLIN = "tosnung",
    HUMAN = "zurko",
    DWARF = "tholest"
  },
  ["TYPHOON"] = {
    ELF = "mÃºya",
    GOBLIN = "xÃ¶mlox",
    HUMAN = "kafek",
    DWARF = "tishak"
  },
  ["HURRICANE"] = {
    ELF = "iwethi",
    GOBLIN = "tosm",
    HUMAN = "satheth",
    DWARF = "tharith"
  },
  ["GALE"] = {
    ELF = "imiwa",
    GOBLIN = "odmu",
    HUMAN = "irka",
    DWARF = "vutram"
  },
  ["TORNADO"] = {
    ELF = "ereyi",
    GOBLIN = "muko",
    HUMAN = "idri",
    DWARF = "shotom"
  },
  ["HAIL GREET"] = {
    ELF = "bili",
    GOBLIN = "obu",
    HUMAN = "reme",
    DWARF = "Ã¯lun"
  },
  ["HAIL ICE"] = {
    ELF = "eriÃ¿a",
    GOBLIN = "spostnal",
    HUMAN = "gelu",
    DWARF = "rÃ¢luk"
  },
  ["HALE"] = {
    ELF = "ilimi",
    GOBLIN = "lÃªzen",
    HUMAN = "ashcir",
    DWARF = "vosut"
  },
  ["ROBUST"] = {
    ELF = "milafe",
    GOBLIN = "ospong",
    HUMAN = "atup",
    DWARF = "sÃ»bil"
  },
  ["HARDY"] = {
    ELF = "otheta",
    GOBLIN = "slong",
    HUMAN = "vost",
    DWARF = "ifin"
  },
  ["VIGOR"] = {
    ELF = "Ã¬le",
    GOBLIN = "botun",
    HUMAN = "bok",
    DWARF = "okosh"
  },
  ["AIR"] = {
    ELF = "imÃ¬",
    GOBLIN = "xusmzÃ»k",
    HUMAN = "idem",
    DWARF = "zafal"
  },
  ["SPLASH"] = {
    ELF = "wara",
    GOBLIN = "ath",
    HUMAN = "ofo",
    DWARF = "rulush"
  },
  ["DABBLE"] = {
    ELF = "aquane",
    GOBLIN = "naxÃ´b",
    HUMAN = "bekdil",
    DWARF = "gikut"
  },
  ["DOUSE"] = {
    ELF = "refa",
    GOBLIN = "spudta",
    HUMAN = "togir",
    DWARF = "rem"
  },
  ["DRENCH"] = {
    ELF = "cedo",
    GOBLIN = "oslosm",
    HUMAN = "ispsug",
    DWARF = "thikthog"
  },
  ["MOIST"] = {
    ELF = "oci",
    GOBLIN = "Ã»rer",
    HUMAN = "sedast",
    DWARF = "idash"
  },
  ["PLUNGE"] = {
    ELF = "calathi",
    GOBLIN = "bod",
    HUMAN = "nulce",
    DWARF = "tathtat"
  },
  ["SHOWER"] = {
    ELF = "bali",
    GOBLIN = "gÃ¢xu",
    HUMAN = "ethlal",
    DWARF = "mesir"
  },
  ["SLOP"] = {
    ELF = "fuvi",
    GOBLIN = "bul",
    HUMAN = "quihu",
    DWARF = "lirÃ©r"
  },
  ["SLOSH"] = {
    ELF = "eye",
    GOBLIN = "ozstur",
    HUMAN = "uki",
    DWARF = "Ã®lkeb"
  },
  ["SOAK"] = {
    ELF = "lafo",
    GOBLIN = "lod",
    HUMAN = "budzu",
    DWARF = "adag"
  },
  ["SPATTER"] = {
    ELF = "aci",
    GOBLIN = "otkel",
    HUMAN = "samspi",
    DWARF = "isak"
  },
  ["SPLATTER"] = {
    ELF = "idata",
    GOBLIN = "slaz",
    HUMAN = "gethdaz",
    DWARF = "kekim"
  },
  ["SPRAY"] = {
    ELF = "cirono",
    GOBLIN = "tostra",
    HUMAN = "taba",
    DWARF = "bÃ¢sen"
  },
  ["SPREAD"] = {
    ELF = "faÃ¿ile",
    GOBLIN = "unug",
    HUMAN = "pos",
    DWARF = "koman"
  },
  ["SPRINKLE"] = {
    ELF = "omula",
    GOBLIN = "uslÃ»r",
    HUMAN = "cosin",
    DWARF = "imesh"
  },
  ["TWINKLE"] = {
    ELF = "icica",
    GOBLIN = "tod",
    HUMAN = "istra",
    DWARF = "shetbÃªth"
  },
  ["SQUIRT"] = {
    ELF = "fÃ²ri",
    GOBLIN = "sur",
    HUMAN = "tuthru",
    DWARF = "ulÃ¥b"
  },
  ["WAD"] = {
    ELF = "bithemi",
    GOBLIN = "stroxzak",
    HUMAN = "dap",
    DWARF = "dogik"
  },
  ["WADE"] = {
    ELF = "ethefa",
    GOBLIN = "muspbo",
    HUMAN = "huro",
    DWARF = "rodim"
  },
  ["WET"] = {
    ELF = "bamefa",
    GOBLIN = "ugust",
    HUMAN = "ukor",
    DWARF = "kathil"
  },
  ["FADE"] = {
    ELF = "mÃ¨fi",
    GOBLIN = "snung",
    HUMAN = "lomu",
    DWARF = "Ã¶ndin"
  },
  ["COLORLESS"] = {
    ELF = "ace",
    GOBLIN = "odmo",
    HUMAN = "otod",
    DWARF = "mekur"
  },
  ["BLANCH"] = {
    ELF = "cepe",
    GOBLIN = "snod",
    HUMAN = "oprig",
    DWARF = "enoz"
  },
  ["BLEACH"] = {
    ELF = "fataba",
    GOBLIN = "snorbÃ»",
    HUMAN = "thremlu",
    DWARF = "satneng"
  },
  ["BLENCH"] = {
    ELF = "wiritha",
    GOBLIN = "osum",
    HUMAN = "vesh",
    DWARF = "rotig"
  },
  ["FLINCH"] = {
    ELF = "Ã¹ceÃ¿i",
    GOBLIN = "Ã¢stong",
    HUMAN = "cac",
    DWARF = "sofÃ»sh"
  },
  ["APPEAR"] = {
    ELF = "uli",
    GOBLIN = "arur",
    HUMAN = "uÃ±ir",
    DWARF = "asrer"
  },
  ["DISAPPEAR"] = {
    ELF = "Ã©fafÃº",
    GOBLIN = "slole",
    HUMAN = "norod",
    DWARF = "ozleb"
  },
  ["DISSOLVE"] = {
    ELF = "etawe",
    GOBLIN = "gasm",
    HUMAN = "xat",
    DWARF = "etath"
  },
  ["DULL"] = {
    ELF = "esa",
    GOBLIN = "ngest",
    HUMAN = "nid",
    DWARF = "rumad"
  },
  ["EVAPORATE"] = {
    ELF = "Ã¨la",
    GOBLIN = "alum",
    HUMAN = "kelkif",
    DWARF = "esÃ¤st"
  },
  ["LUSTER"] = {
    ELF = "lorÃ©",
    GOBLIN = "gen",
    HUMAN = "icgil",
    DWARF = "suvas"
  },
  ["TONE"] = {
    ELF = "wamiwi",
    GOBLIN = "zukÃ¥x",
    HUMAN = "imbo",
    DWARF = "bal"
  },
  ["VANISH"] = {
    ELF = "tathali",
    GOBLIN = "spastrum",
    HUMAN = "vithba",
    DWARF = "oshot"
  },
  ["WASH"] = {
    ELF = "lebovo",
    GOBLIN = "lulo",
    HUMAN = "tega",
    DWARF = "stelid"
  },
  ["ABATE"] = {
    ELF = "vithi",
    GOBLIN = "xubok",
    HUMAN = "nogu",
    DWARF = "med"
  },
  ["DECLINE"] = {
    ELF = "tona",
    GOBLIN = "slol",
    HUMAN = "zengtho",
    DWARF = "inir"
  },
  ["DETERIORATE"] = {
    ELF = "femiyÃ³",
    GOBLIN = "gesnÃ¶",
    HUMAN = "sulak",
    DWARF = "sÃ®bosh"
  },
  ["DIMINISH"] = {
    ELF = "ike",
    GOBLIN = "lÃ´mÃ»",
    HUMAN = "mota",
    DWARF = "lunrud"
  },
  ["DISPERSE"] = {
    ELF = "ivire",
    GOBLIN = "Ã¤gngu",
    HUMAN = "jori",
    DWARF = "olum"
  },
  ["DROOP"] = {
    ELF = "eÃ¿i",
    GOBLIN = "zoslu",
    HUMAN = "smoma",
    DWARF = "shuk"
  },
  ["DWINDLE"] = {
    ELF = "Ã¿ofe",
    GOBLIN = "dusp",
    HUMAN = "dugvur",
    DWARF = "Ã´ler"
  },
  ["KINDLE"] = {
    ELF = "mocuri",
    GOBLIN = "omngo",
    HUMAN = "radi",
    DWARF = "stizash"
  },
  ["STOKE"] = {
    ELF = "ici",
    GOBLIN = "orar",
    HUMAN = "ezif",
    DWARF = "gusgash"
  },
  ["POKE"] = {
    ELF = "ricowe",
    GOBLIN = "rul",
    HUMAN = "cobi",
    DWARF = "Ã¯tsas"
  },
  ["STIR"] = {
    ELF = "Ã§ara",
    GOBLIN = "oga",
    HUMAN = "lemhuh",
    DWARF = "edan"
  },
  ["FEED"] = {
    ELF = "nawi",
    GOBLIN = "Ã´ngtum",
    HUMAN = "lapa",
    DWARF = "ked"
  },
  ["FAIL"] = {
    ELF = "owe",
    GOBLIN = "stul",
    HUMAN = "nusko",
    DWARF = "ungÃ¨g"
  },
  ["LANGUISH"] = {
    ELF = "amafe",
    GOBLIN = "slurob",
    HUMAN = "strÃ¡th",
    DWARF = "merrang"
  },
  ["LESSEN"] = {
    ELF = "ethere",
    GOBLIN = "snokuz",
    HUMAN = "odod",
    DWARF = "gudid"
  },
  ["LESSON"] = {
    ELF = "eÃ¿eyo",
    GOBLIN = "stung",
    HUMAN = "teme",
    DWARF = "kashez"
  },
  ["TEACH"] = {
    ELF = "maci",
    GOBLIN = "ungnÃ´",
    HUMAN = "rossu",
    DWARF = "amal"
  },
  ["MASTERY"] = {
    ELF = "Ã¿amoru",
    GOBLIN = "ukoz",
    HUMAN = "bastsan",
    DWARF = "athnÃ®r"
  },
  ["PERISH"] = {
    ELF = "more",
    GOBLIN = "guspÃ»",
    HUMAN = "zulshag",
    DWARF = "shithath"
  },
  ["SHRIVEL"] = {
    ELF = "cice",
    GOBLIN = "kosto",
    HUMAN = "shasik",
    DWARF = "istik"
  },
  ["SINK"] = {
    ELF = "gife",
    GOBLIN = "sposnu",
    HUMAN = "ewom",
    DWARF = "akmam"
  },
  ["TAPER"] = {
    ELF = "mivocÃ¬",
    GOBLIN = "rol",
    HUMAN = "meka",
    DWARF = "timnÃ¤r"
  },
  ["THIN"] = {
    ELF = "rini",
    GOBLIN = "spusm",
    HUMAN = "isac",
    DWARF = "elis"
  },
  ["TIRE"] = {
    ELF = "coru",
    GOBLIN = "urab",
    HUMAN = "sug",
    DWARF = "kan"
  },
  ["WANE"] = {
    ELF = "iyicÃ¬",
    GOBLIN = "ulut",
    HUMAN = "dolil",
    DWARF = "lelum"
  },
  ["WEAK"] = {
    ELF = "eneme",
    GOBLIN = "tosno",
    HUMAN = "rith",
    DWARF = "othil"
  },
  ["WILT"] = {
    ELF = "rÃ³nira",
    GOBLIN = "ulta",
    HUMAN = "nathob",
    DWARF = "othÃ´s"
  },
  ["WITHER"] = {
    ELF = "uthe",
    GOBLIN = "ngab",
    HUMAN = "omre",
    DWARF = "nentuk"
  },
  ["HONOR"] = {
    ELF = "fidi",
    GOBLIN = "rum",
    HUMAN = "uthros",
    DWARF = "dural"
  },
  ["ADORE"] = {
    ELF = "emofe",
    GOBLIN = "loma",
    HUMAN = "emim",
    DWARF = "salir"
  },
  ["ADULATE"] = {
    ELF = "arare",
    GOBLIN = "ngagÃ»s",
    HUMAN = "tuÃ±ik",
    DWARF = "kulbet"
  },
  ["CELEBRATE"] = {
    ELF = "yipi",
    GOBLIN = "axngu",
    HUMAN = "shanum",
    DWARF = "fazÃ­s"
  },
  ["CONFIDENT"] = {
    ELF = "emepe",
    GOBLIN = "susus",
    HUMAN = "izem",
    DWARF = "thikÃ©n"
  },
  ["DEFERENCE"] = {
    ELF = "Ã¨ci",
    GOBLIN = "spongku",
    HUMAN = "arod",
    DWARF = "Ã»lmush"
  },
  ["DEITY"] = {
    ELF = "ricafa",
    GOBLIN = "alsmust",
    HUMAN = "ahang",
    DWARF = "mishar"
  },
  ["DISTINCT"] = {
    ELF = "leneli",
    GOBLIN = "snosm",
    HUMAN = "thili",
    DWARF = "tastrod"
  },
  ["ELEVATE"] = {
    ELF = "madi",
    GOBLIN = "snÃ»snad",
    HUMAN = "geral",
    DWARF = "todÃ¶r"
  },
  ["ESTEEM"] = {
    ELF = "ayi",
    GOBLIN = "usÃªk",
    HUMAN = "anlar",
    DWARF = "ostath"
  },
  ["EXALT"] = {
    ELF = "Ã¿iwere",
    GOBLIN = "ozok",
    HUMAN = "zoka",
    DWARF = "thasdoth"
  },
  ["FAME"] = {
    ELF = "icite",
    GOBLIN = "sluslu",
    HUMAN = "rogon",
    DWARF = "belal"
  },
  ["FEALTY"] = {
    ELF = "felefa",
    GOBLIN = "stang",
    HUMAN = "mathras",
    DWARF = "ston"
  },
  ["HOMAGE"] = {
    ELF = "bilire",
    GOBLIN = "osmung",
    HUMAN = "upnal",
    DWARF = "rÃ­bar"
  },
  ["MORTAL"] = {
    ELF = "metha",
    GOBLIN = "aspdo",
    HUMAN = "Ã¡lat",
    DWARF = "tunom"
  },
  ["IMMORTAL"] = {
    ELF = "monÃ­",
    GOBLIN = "ostsnot",
    HUMAN = "athri",
    DWARF = "kudar"
  },
  ["LAUD"] = {
    ELF = "fÃ©mava",
    GOBLIN = "osla",
    HUMAN = "ilo",
    DWARF = "gÃ©bar"
  },
  ["OBEISANCE"] = {
    ELF = "linifa",
    GOBLIN = "ulbun",
    HUMAN = "degnu",
    DWARF = "nothok"
  },
  ["PRAISE"] = {
    ELF = "rafici",
    GOBLIN = "xÃ´slo",
    HUMAN = "on",
    DWARF = "libad"
  },
  ["PRESTIGE"] = {
    ELF = "itheÃ¿i",
    GOBLIN = "tata",
    HUMAN = "piral",
    DWARF = "gemur"
  },
  ["RENOWN"] = {
    ELF = "fepiri",
    GOBLIN = "oxÃ¢sp",
    HUMAN = "pessal",
    DWARF = "elbel"
  },
  ["REPUTATION"] = {
    ELF = "casowi",
    GOBLIN = "sluk",
    HUMAN = "thinir",
    DWARF = "ennol"
  },
  ["TRIBUTE"] = {
    ELF = "fivo",
    GOBLIN = "erxut",
    HUMAN = "bendi",
    DWARF = "amnek"
  },
  ["WORSHIP"] = {
    ELF = "cili",
    GOBLIN = "Ã¶rÃ¤",
    HUMAN = "isman",
    DWARF = "soloz"
  },
  ["CHASTITY"] = {
    ELF = "uni",
    GOBLIN = "zole",
    HUMAN = "laro",
    DWARF = "musÃ¶d"
  },
  ["COURAGE"] = {
    ELF = "Ã­fatha",
    GOBLIN = "stobsa",
    HUMAN = "sol",
    DWARF = "samam"
  },
  ["DECENT"] = {
    ELF = "ceci",
    GOBLIN = "usna",
    HUMAN = "risas",
    DWARF = "ethad"
  },
  ["GOOD"] = {
    ELF = "ethana",
    GOBLIN = "zos",
    HUMAN = "are",
    DWARF = "eshon"
  },
  ["INNOCENT"] = {
    ELF = "theta",
    GOBLIN = "mÃ¥sp",
    HUMAN = "astan",
    DWARF = "etÃ³m"
  },
  ["MODEST"] = {
    ELF = "themu",
    GOBLIN = "maspxen",
    HUMAN = "orda",
    DWARF = "Ã¨rnam"
  },
  ["PRINCIPLE"] = {
    ELF = "olesi",
    GOBLIN = "odsnusp",
    HUMAN = "bal",
    DWARF = "kethil"
  },
  ["PURE"] = {
    ELF = "elufi",
    GOBLIN = "rotsmam",
    HUMAN = "kemsa",
    DWARF = "enam"
  },
  ["RIGHTEOUSNESS"] = {
    ELF = "aliwe",
    GOBLIN = "osmob",
    HUMAN = "lihost",
    DWARF = "inush"
  },
  ["TRUTH"] = {
    ELF = "rena",
    GOBLIN = "ustrul",
    HUMAN = "cusal",
    DWARF = "atol"
  },
  ["TRUTHFUL"] = {
    ELF = "Ã¨Ã¿ida",
    GOBLIN = "ospsos",
    HUMAN = "ada",
    DWARF = "Ã¶sir"
  },
  ["VIRGIN"] = {
    ELF = "elica",
    GOBLIN = "zustun",
    HUMAN = "cisli",
    DWARF = "vathez"
  },
  ["VIRGINITY"] = {
    ELF = "rireni",
    GOBLIN = "nangaz",
    HUMAN = "esmmi",
    DWARF = "furÃ t"
  },
  ["HOLD"] = {
    ELF = "eÃ¿a",
    GOBLIN = "oxstrar",
    HUMAN = "fel",
    DWARF = "kegeth"
  },
  ["SCALD"] = {
    ELF = "ethera",
    GOBLIN = "dusmud",
    HUMAN = "ronik",
    DWARF = "cudÃ¯st"
  },
  ["SCALE VERB"] = {
    ELF = "etÃ©we",
    GOBLIN = "Ã»d",
    HUMAN = "thalo",
    DWARF = "laz"
  },
  ["SCALE SKIN"] = {
    ELF = "mafi",
    GOBLIN = "reng",
    HUMAN = "thep",
    DWARF = "kÃ¥tÃ¢k"
  },
  ["CLAN"] = {
    ELF = "polefÃ¹",
    GOBLIN = "osnog",
    HUMAN = "gabat",
    DWARF = "thedak"
  },
  ["LABYRINTH"] = {
    ELF = "wÃ­thona",
    GOBLIN = "langul",
    HUMAN = "nethrez",
    DWARF = "lumnum"
  },
  ["MAZE"] = {
    ELF = "aco",
    GOBLIN = "kure",
    HUMAN = "espir",
    DWARF = "Ã´sed"
  },
  ["WEB"] = {
    ELF = "ilu",
    GOBLIN = "ngostong",
    HUMAN = "mete",
    DWARF = "orshar"
  },
  ["CROWD"] = {
    ELF = "deca",
    GOBLIN = "okmo",
    HUMAN = "gospo",
    DWARF = "thad"
  },
  ["FAMILY"] = {
    ELF = "larami",
    GOBLIN = "aslÃ¶x",
    HUMAN = "abla",
    DWARF = "shan"
  },
  ["KIN"] = {
    ELF = "pima",
    GOBLIN = "orax",
    HUMAN = "sisha",
    DWARF = "ellest"
  },
  ["MOB"] = {
    ELF = "efiva",
    GOBLIN = "nerom",
    HUMAN = "shasttol",
    DWARF = "odgÃºb"
  },
  ["ORGAN"] = {
    ELF = "ethÃ¹",
    GOBLIN = "baxxe",
    HUMAN = "stama",
    DWARF = "inash"
  },
  ["ORGANIZE"] = {
    ELF = "efe",
    GOBLIN = "xaz",
    HUMAN = "jestri",
    DWARF = "stegÃ«th"
  },
  ["MESH"] = {
    ELF = "maÃ¿ithe",
    GOBLIN = "zugu",
    HUMAN = "upek",
    DWARF = "zithis"
  },
  ["TANGLE"] = {
    ELF = "folÃ­",
    GOBLIN = "uzÃ´ng",
    HUMAN = "spibsa",
    DWARF = "lerteth"
  },
  ["ENTANGLE"] = {
    ELF = "nÃ­cawe",
    GOBLIN = "oxang",
    HUMAN = "spepip",
    DWARF = "stistmig"
  },
  ["PUZZLE"] = {
    ELF = "cuquimo",
    GOBLIN = "agak",
    HUMAN = "necar",
    DWARF = "luslem"
  },
  ["PERPLEX"] = {
    ELF = "ili",
    GOBLIN = "mÃ¤llu",
    HUMAN = "dencoth",
    DWARF = "sherik"
  },
  ["QUANDARY"] = {
    ELF = "nona",
    GOBLIN = "nunlod",
    HUMAN = "daslut",
    DWARF = "zukthist"
  },
  ["COMBINE"] = {
    ELF = "menadi",
    GOBLIN = "bosu",
    HUMAN = "abpa",
    DWARF = "artob"
  },
  ["FLICKER"] = {
    ELF = "fedÃ­",
    GOBLIN = "ngob",
    HUMAN = "eve",
    DWARF = "nÃ«las"
  },
  ["BRAND"] = {
    ELF = "thali",
    GOBLIN = "uslot",
    HUMAN = "ebbak",
    DWARF = "zes"
  },
  ["SINGE"] = {
    ELF = "watha",
    GOBLIN = "stot",
    HUMAN = "thetal",
    DWARF = "nÃªcik"
  },
  ["SEAR"] = {
    ELF = "fevu",
    GOBLIN = "slodse",
    HUMAN = "adoth",
    DWARF = "Ã»thir"
  },
  ["SCORCH"] = {
    ELF = "dipÃ­",
    GOBLIN = "snumnÃ¶",
    HUMAN = "belrok",
    DWARF = "othlest"
  },
  ["ROAST"] = {
    ELF = "refe",
    GOBLIN = "uspen",
    HUMAN = "stoltad",
    DWARF = "ibesh"
  },
  ["PARCH"] = {
    ELF = "Ã­ro",
    GOBLIN = "lunguk",
    HUMAN = "nesim",
    DWARF = "fash"
  },
  ["IGNITE"] = {
    ELF = "quala",
    GOBLIN = "kustro",
    HUMAN = "streti",
    DWARF = "anist"
  },
  ["INCINERATE"] = {
    ELF = "corape",
    GOBLIN = "baxstut",
    HUMAN = "tedaz",
    DWARF = "Ã²rdir"
  },
  ["GLOW"] = {
    ELF = "fone",
    GOBLIN = "sad",
    HUMAN = "quemer",
    DWARF = "rab"
  },
  ["CREMATE"] = {
    ELF = "enafe",
    GOBLIN = "ukas",
    HUMAN = "thrimes",
    DWARF = "orshet"
  },
  ["FACTION"] = {
    ELF = "anoni",
    GOBLIN = "osmrur",
    HUMAN = "ozo",
    DWARF = "uzlir"
  },
  ["CREW"] = {
    ELF = "nonu",
    GOBLIN = "ezrÃ»",
    HUMAN = "Ã±esik",
    DWARF = "ginet"
  },
  ["VESSEL"] = {
    ELF = "careci",
    GOBLIN = "ngur",
    HUMAN = "emeg",
    DWARF = "eral"
  },
  ["LEAGUE GROUP"] = {
    ELF = "cuwo",
    GOBLIN = "roso",
    HUMAN = "thaguk",
    DWARF = "ilash"
  },
  ["COOPERATE"] = {
    ELF = "lace",
    GOBLIN = "oknus",
    HUMAN = "ame",
    DWARF = "etnÃ r"
  },
  ["GROUP"] = {
    ELF = "melara",
    GOBLIN = "snÃ¥d",
    HUMAN = "besti",
    DWARF = "tomÃªm"
  },
  ["GANG"] = {
    ELF = "ciya",
    GOBLIN = "odot",
    HUMAN = "dotep",
    DWARF = "insÃ©l"
  },
  ["FELLOWSHIP"] = {
    ELF = "diri",
    GOBLIN = "xol",
    HUMAN = "dasar",
    DWARF = "riril"
  },
  ["PARTNER"] = {
    ELF = "cani",
    GOBLIN = "smuksmum",
    HUMAN = "zemel",
    DWARF = "thimshur"
  },
  ["RIDDLE"] = {
    ELF = "pife",
    GOBLIN = "ngÃ´rdax",
    HUMAN = "pestrat",
    DWARF = "nokgol"
  },
  ["ROUT"] = {
    ELF = "lanisi",
    GOBLIN = "remzu",
    HUMAN = "lasod",
    DWARF = "mÃ¶zir"
  },
  ["SCRAPE"] = {
    ELF = "afÃ­",
    GOBLIN = "odna",
    HUMAN = "bujit",
    DWARF = "igath"
  },
  ["SCRAP"] = {
    ELF = "sama",
    GOBLIN = "smunok",
    HUMAN = "pob",
    DWARF = "gasir"
  },
  ["SCOUR"] = {
    ELF = "rÃ¬fi",
    GOBLIN = "Ã¤z",
    HUMAN = "iclo",
    DWARF = "bubnus"
  },
  ["SCRUB"] = {
    ELF = "varoli",
    GOBLIN = "gata",
    HUMAN = "desa",
    DWARF = "Ã¯thod"
  },
  ["SHAKE"] = {
    ELF = "nurami",
    GOBLIN = "tuz",
    HUMAN = "aloc",
    DWARF = "uthmik"
  },
  ["SOAP"] = {
    ELF = "dathe",
    GOBLIN = "snubez",
    HUMAN = "kamven",
    DWARF = "uben"
  },
  ["SPONGE"] = {
    ELF = "meca",
    GOBLIN = "gestrast",
    HUMAN = "muma",
    DWARF = "adbok"
  },
  ["SWEEP"] = {
    ELF = "oro",
    GOBLIN = "oslÃ¶",
    HUMAN = "begi",
    DWARF = "ronush"
  },
  ["WHISKER"] = {
    ELF = "nithe",
    GOBLIN = "aro",
    HUMAN = "zega",
    DWARF = "rikkir"
  },
  ["FASTEN"] = {
    ELF = "thuca",
    GOBLIN = "rogux",
    HUMAN = "bithar",
    DWARF = "thiz"
  },
  ["WINNOW"] = {
    ELF = "reyine",
    GOBLIN = "spaspgul",
    HUMAN = "nosta",
    DWARF = "lakÃ l"
  },
  ["WIPE"] = {
    ELF = "niro",
    GOBLIN = "slolspo",
    HUMAN = "ladgi",
    DWARF = "rÃ´ber"
  },
  ["CLENCH"] = {
    ELF = "fare",
    GOBLIN = "susnÃ»",
    HUMAN = "thuslax",
    DWARF = "egast"
  },
  ["CLINCH"] = {
    ELF = "lothe",
    GOBLIN = "nÃ»ng",
    HUMAN = "dipug",
    DWARF = "akgos"
  },
  ["CLOUT"] = {
    ELF = "naco",
    GOBLIN = "snosstrosp",
    HUMAN = "obol",
    DWARF = "zatam"
  },
  ["CLUTCH"] = {
    ELF = "afedi",
    GOBLIN = "kasta",
    HUMAN = "cero",
    DWARF = "sholid"
  },
  ["DOMINATE"] = {
    ELF = "rayathi",
    GOBLIN = "zuko",
    HUMAN = "utast",
    DWARF = "akest"
  },
  ["DOMINION"] = {
    ELF = "thase",
    GOBLIN = "snumud",
    HUMAN = "alnos",
    DWARF = "thun"
  },
  ["GRASP"] = {
    ELF = "Ã§omo",
    GOBLIN = "spubta",
    HUMAN = "asmur",
    DWARF = "gÃ­dthur"
  },
  ["INFLUENCE"] = {
    ELF = "rede",
    GOBLIN = "sor",
    HUMAN = "thur",
    DWARF = "immast"
  },
  ["OWN"] = {
    ELF = "athÃ²fe",
    GOBLIN = "doxon",
    HUMAN = "rodoh",
    DWARF = "sanreb"
  },
  ["OWNERSHIP"] = {
    ELF = "enara",
    GOBLIN = "esmen",
    HUMAN = "pusap",
    DWARF = "mÃ¯kstal"
  },
  ["TENACITY"] = {
    ELF = "Ã²nale",
    GOBLIN = "stÃ´rngut",
    HUMAN = "uzo",
    DWARF = "vudnis"
  },
  ["BIND"] = {
    ELF = "avera",
    GOBLIN = "xedub",
    HUMAN = "uti",
    DWARF = "estun"
  },
  ["CARRY"] = {
    ELF = "elaye",
    GOBLIN = "uta",
    HUMAN = "ucaf",
    DWARF = "ozkak"
  },
  ["CATCH"] = {
    ELF = "ewi",
    GOBLIN = "smabek",
    HUMAN = "Ã±ik",
    DWARF = "Ã¥kum"
  },
  ["CONFINE"] = {
    ELF = "cara",
    GOBLIN = "otak",
    HUMAN = "tokda",
    DWARF = "kacoth"
  },
  ["CONTAIN"] = {
    ELF = "thale",
    GOBLIN = "ustÃªx",
    HUMAN = "puti",
    DWARF = "etost"
  },
  ["CRADLE"] = {
    ELF = "mapi",
    GOBLIN = "dusmun",
    HUMAN = "wuspin",
    DWARF = "arban"
  },
  ["EMBRACE"] = {
    ELF = "thilu",
    GOBLIN = "rombu",
    HUMAN = "cusith",
    DWARF = "kurol"
  },
  ["POOL"] = {
    ELF = "pati",
    GOBLIN = "tostgud",
    HUMAN = "nique",
    DWARF = "agsal"
  },
  ["SOCIETY"] = {
    ELF = "tharale",
    GOBLIN = "ungsmol",
    HUMAN = "thespde",
    DWARF = "rethal"
  },
  ["CIRCLE"] = {
    ELF = "zocisa",
    GOBLIN = "strox",
    HUMAN = "aslu",
    DWARF = "oshur"
  },
  ["SQUARE"] = {
    ELF = "rana",
    GOBLIN = "olxo",
    HUMAN = "aquov",
    DWARF = "vathsith"
  },
  ["TRIANGLE"] = {
    ELF = "oneni",
    GOBLIN = "gonga",
    HUMAN = "amic",
    DWARF = "bithsÃªst"
  },
  ["CONNECT"] = {
    ELF = "camÃ²re",
    GOBLIN = "Ã¤kon",
    HUMAN = "geb",
    DWARF = "kezkÃ­g"
  },
  ["MERGE"] = {
    ELF = "Ã¿aba",
    GOBLIN = "zurdos",
    HUMAN = "lecbe",
    DWARF = "kir"
  },
  ["CONFUSE"] = {
    ELF = "ifebo",
    GOBLIN = "stestrak",
    HUMAN = "devsem",
    DWARF = "shadmal"
  },
  ["COMPLEX"] = {
    ELF = "thini",
    GOBLIN = "guspo",
    HUMAN = "nedul",
    DWARF = "Ã¡dol"
  },
  ["MEANDER"] = {
    ELF = "thefaro",
    GOBLIN = "tun",
    HUMAN = "tapstren",
    DWARF = "ablish"
  },
  ["MUDDLE"] = {
    ELF = "memefi",
    GOBLIN = "akÃ¤z",
    HUMAN = "nothra",
    DWARF = "shislug"
  },
  ["BEWILDER"] = {
    ELF = "iÃ¿e",
    GOBLIN = "ostrug",
    HUMAN = "quamun",
    DWARF = "zutshosh"
  },
  ["MORASS"] = {
    ELF = "fethavo",
    GOBLIN = "ebol",
    HUMAN = "milub",
    DWARF = "ogtum"
  },
  ["PROBLEM"] = {
    ELF = "dithi",
    GOBLIN = "ngusmsta",
    HUMAN = "strospi",
    DWARF = "batÃ´k"
  },
  ["INTRICATE"] = {
    ELF = "lida",
    GOBLIN = "sermok",
    HUMAN = "naspa",
    DWARF = "izkil"
  },
  ["FLUSH"] = {
    ELF = "ececi",
    GOBLIN = "tango",
    HUMAN = "thudas",
    DWARF = "ireg"
  },
  ["MOP"] = {
    ELF = "recathu",
    GOBLIN = "exa",
    HUMAN = "gom",
    DWARF = "ushlub"
  },
  ["POLISH"] = {
    ELF = "canene",
    GOBLIN = "lubam",
    HUMAN = "eko",
    DWARF = "deleth"
  },
  ["PURGE"] = {
    ELF = "ebeca",
    GOBLIN = "dedge",
    HUMAN = "caku",
    DWARF = "thetust"
  },
  ["RASP"] = {
    ELF = "laba",
    GOBLIN = "enga",
    HUMAN = "boki",
    DWARF = "stigaz"
  },
  ["RINSE"] = {
    ELF = "ithaya",
    GOBLIN = "uxmod",
    HUMAN = "coÃ±e",
    DWARF = "ethab"
  },
  ["BAND OBJECT"] = {
    ELF = "isi",
    GOBLIN = "dozo",
    HUMAN = "mones",
    DWARF = "emÃ¤th"
  },
  ["BAND GROUP"] = {
    ELF = "ebe",
    GOBLIN = "anketh",
    HUMAN = "osda",
    DWARF = "konad"
  },
  ["TALL"] = {
    ELF = "aÃ¿eva",
    GOBLIN = "Ã¢s",
    HUMAN = "rismu",
    DWARF = "shukar"
  },
  ["SHORT"] = {
    ELF = "coci",
    GOBLIN = "Ã´bang",
    HUMAN = "pasub",
    DWARF = "idrom"
  },
  ["BULBOUS"] = {
    ELF = "enate",
    GOBLIN = "usm",
    HUMAN = "lucog",
    DWARF = "gubel"
  },
  ["BULB"] = {
    ELF = "pevÃ³",
    GOBLIN = "ulno",
    HUMAN = "timik",
    DWARF = "egeb"
  },
  ["ALLY"] = {
    ELF = "Ã§uthÃ¨",
    GOBLIN = "oslem",
    HUMAN = "abba",
    DWARF = "astel"
  },
  ["ALLIANCE"] = {
    ELF = "iline",
    GOBLIN = "ongxa",
    HUMAN = "betca",
    DWARF = "boshut"
  },
  ["ALLEGIANCE"] = {
    ELF = "laciÃ¿a",
    GOBLIN = "spamngasp",
    HUMAN = "nubi",
    DWARF = "uzan"
  },
  ["COALITION"] = {
    ELF = "niciba",
    GOBLIN = "spubxu",
    HUMAN = "lusko",
    DWARF = "ranzar"
  },
  ["COAL"] = {
    ELF = "ipa",
    GOBLIN = "egkast",
    HUMAN = "shud",
    DWARF = "rÃ®sen"
  },
  ["ENJOY"] = {
    ELF = "niceci",
    GOBLIN = "sluz",
    HUMAN = "almo",
    DWARF = "nakas"
  },
  ["FONDLE"] = {
    ELF = "fora",
    GOBLIN = "smur",
    HUMAN = "dapen",
    DWARF = "gatiz"
  },
  ["HANDLE OBJECT"] = {
    ELF = "mithi",
    GOBLIN = "bon",
    HUMAN = "mim",
    DWARF = "erush"
  },
  ["HANDLE VERB"] = {
    ELF = "thawa",
    GOBLIN = "smor",
    HUMAN = "samo",
    DWARF = "shameb"
  },
  ["IMPRISON"] = {
    ELF = "loyara",
    GOBLIN = "nogek",
    HUMAN = "usmik",
    DWARF = "ushesh"
  },
  ["NOURISH"] = {
    ELF = "memÃ³thi",
    GOBLIN = "Ã»mu",
    HUMAN = "apo",
    DWARF = "katthir"
  },
  ["SQUEEZE"] = {
    ELF = "ribi",
    GOBLIN = "sukxusm",
    HUMAN = "laroth",
    DWARF = "Ã­kthag"
  },
  ["TRAMMEL"] = {
    ELF = "thilini",
    GOBLIN = "ommul",
    HUMAN = "ushus",
    DWARF = "rÃ¬thar"
  },
  ["VICE"] = {
    ELF = "niÃ¿a",
    GOBLIN = "ngoso",
    HUMAN = "bazsa",
    DWARF = "sizir"
  },
  ["VISE"] = {
    ELF = "midebÃ­",
    GOBLIN = "snol",
    HUMAN = "kÃ¡d",
    DWARF = "tost"
  },
  ["DEFECT FAULT"] = {
    ELF = "muce",
    GOBLIN = "nelo",
    HUMAN = "ngab",
    DWARF = "alÃ»th"
  },
  ["PERFECT"] = {
    ELF = "equuyi",
    GOBLIN = "mÃ¶smlo",
    HUMAN = "esmin",
    DWARF = "ator"
  },
  ["GEM"] = {
    ELF = "eruwa",
    GOBLIN = "straza",
    HUMAN = "ves",
    DWARF = "kadÃ´l"
  },
  ["JEWEL"] = {
    ELF = "nifi",
    GOBLIN = "etog",
    HUMAN = "cobim",
    DWARF = "istrath"
  },
  ["WIELD"] = {
    ELF = "mazadi",
    GOBLIN = "Ã¶l",
    HUMAN = "ir",
    DWARF = "shos"
  },
  ["WRING"] = {
    ELF = "Ã¨ni",
    GOBLIN = "azu",
    HUMAN = "ismig",
    DWARF = "ulzest"
  },
  ["CONJUNCTION"] = {
    ELF = "malafo",
    GOBLIN = "ostrusm",
    HUMAN = "stalith",
    DWARF = "kastaz"
  },
  ["BLOT"] = {
    ELF = "enade",
    GOBLIN = "goslust",
    HUMAN = "nastrisp",
    DWARF = "kod"
  },
  ["BLOW"] = {
    ELF = "futhile",
    GOBLIN = "dÃ¶k",
    HUMAN = "uslig",
    DWARF = "etes"
  },
  ["BRUSH"] = {
    ELF = "ecÃ©na",
    GOBLIN = "stato",
    HUMAN = "puji",
    DWARF = "nosing"
  },
  ["CLARIFY"] = {
    ELF = "icila",
    GOBLIN = "studu",
    HUMAN = "luc",
    DWARF = "merig"
  },
  ["CLEANSE"] = {
    ELF = "nemine",
    GOBLIN = "dugut",
    HUMAN = "lelku",
    DWARF = "fushur"
  },
  ["DREDGE"] = {
    ELF = "nevele",
    GOBLIN = "tulo",
    HUMAN = "sethag",
    DWARF = "avog"
  },
  ["ERASE"] = {
    ELF = "emefe",
    GOBLIN = "ubosm",
    HUMAN = "slecol",
    DWARF = "othÃ¶r"
  },
  ["MORSEL"] = {
    ELF = "reci",
    GOBLIN = "azrÃ¶sm",
    HUMAN = "pasmug",
    DWARF = "midil"
  },
  ["MONGREL"] = {
    ELF = "efi",
    GOBLIN = "tusnom",
    HUMAN = "wuvul",
    DWARF = "fevil"
  },
  ["TENDER"] = {
    ELF = "coli",
    GOBLIN = "spÃ«gspung",
    HUMAN = "amsan",
    DWARF = "ittÃ¡s"
  },
  ["URGE"] = {
    ELF = "itheca",
    GOBLIN = "smusla",
    HUMAN = "gasom",
    DWARF = "bakust"
  },
  ["MECHANISM"] = {
    ELF = "cereÃ¿a",
    GOBLIN = "amar",
    HUMAN = "jepum",
    DWARF = "bÃ«mbul"
  },
  ["SMEAR"] = {
    ELF = "Ã©Ã¿ome",
    GOBLIN = "onxo",
    HUMAN = "rir",
    DWARF = "duz"
  },
  ["TATTOO"] = {
    ELF = "ilifi",
    GOBLIN = "stosmÃ»",
    HUMAN = "Ã±absiz",
    DWARF = "zeg"
  },
  ["WEATHER VERB"] = {
    ELF = "ecemu",
    GOBLIN = "ozu",
    HUMAN = "equo",
    DWARF = "edÃ³l"
  },
  ["CRUX"] = {
    ELF = "ate",
    GOBLIN = "xeso",
    HUMAN = "boshkuc",
    DWARF = "kifed"
  },
  ["PEEK"] = {
    ELF = "lera",
    GOBLIN = "snuzaz",
    HUMAN = "leru",
    DWARF = "thet"
  },
  ["SNEAK"] = {
    ELF = "tabami",
    GOBLIN = "lozasp",
    HUMAN = "rorkek",
    DWARF = "ostuk"
  },
  ["ATTIC"] = {
    ELF = "sefi",
    GOBLIN = "umsnosm",
    HUMAN = "pidud",
    DWARF = "endok"
  },
  ["BASEMENT"] = {
    ELF = "neci",
    GOBLIN = "urust",
    HUMAN = "jonic",
    DWARF = "ushat"
  },
  ["DEARTH"] = {
    ELF = "relinu",
    GOBLIN = "laz",
    HUMAN = "ngahen",
    DWARF = "ukosh"
  },
  ["APEX"] = {
    ELF = "thicivi",
    GOBLIN = "stutus",
    HUMAN = "sted",
    DWARF = "lebes"
  },
  ["NADIR"] = {
    ELF = "aneca",
    GOBLIN = "kusnod",
    HUMAN = "cugo",
    DWARF = "limÃºr"
  },
  ["TUNNEL"] = {
    ELF = "thateme",
    GOBLIN = "zutÃ´sp",
    HUMAN = "gujeg",
    DWARF = "Ã³d"
  },
  ["ENTRANCE VERB"] = {
    ELF = "afaya",
    GOBLIN = "atngal",
    HUMAN = "ulo",
    DWARF = "desor"
  },
  ["DELIGHT"] = {
    ELF = "Ã¬be",
    GOBLIN = "zÃ¥n",
    HUMAN = "kemus",
    DWARF = "amith"
  },
  ["JOY"] = {
    ELF = "iÃ¿aso",
    GOBLIN = "onÃ´sm",
    HUMAN = "ebka",
    DWARF = "ilir"
  },
  ["FRIGID"] = {
    ELF = "raci",
    GOBLIN = "kob",
    HUMAN = "ponoc",
    DWARF = "ishol"
  },
  ["ANKLE"] = {
    ELF = "feretu",
    GOBLIN = "xoru",
    HUMAN = "ikar",
    DWARF = "otsus"
  },
  ["ELBOW"] = {
    ELF = "Ã¨na",
    GOBLIN = "espu",
    HUMAN = "sesle",
    DWARF = "mogshum"
  },
  ["PASSION"] = {
    ELF = "siva",
    GOBLIN = "snukang",
    HUMAN = "hethre",
    DWARF = "ishen"
  },
  ["ARDENT"] = {
    ELF = "Ã­ni",
    GOBLIN = "stusang",
    HUMAN = "rotec",
    DWARF = "kÃ­ddir"
  },
  ["STREAM"] = {
    ELF = "nefÃ²la",
    GOBLIN = "smangba",
    HUMAN = "ebi",
    DWARF = "meban"
  },
  ["BOWEL GUT"] = {
    ELF = "iye",
    GOBLIN = "lospad",
    HUMAN = "ngilsho",
    DWARF = "gÃºr"
  },
  ["BOWEL INTERIOR"] = {
    ELF = "awi",
    GOBLIN = "uspum",
    HUMAN = "istrul",
    DWARF = "rodum"
  },
  ["DRILL BORE"] = {
    ELF = "weni",
    GOBLIN = "oslar",
    HUMAN = "strul",
    DWARF = "monang"
  },
  ["DRILL ROUTINE"] = {
    ELF = "ecefe",
    GOBLIN = "ruspzuz",
    HUMAN = "arat",
    DWARF = "thosbut"
  },
  ["BORE DRILL"] = {
    ELF = "ewe",
    GOBLIN = "edzum",
    HUMAN = "aguv",
    DWARF = "atÃªk"
  },
  ["BOREDOM"] = {
    ELF = "fife",
    GOBLIN = "nuslu",
    HUMAN = "roÃ±ad",
    DWARF = "edod"
  },
  ["FLECK"] = {
    ELF = "edi",
    GOBLIN = "ungngo",
    HUMAN = "ipiz",
    DWARF = "astan"
  },
  ["SPOT"] = {
    ELF = "ase",
    GOBLIN = "spuspsot",
    HUMAN = "lurit",
    DWARF = "tangak"
  },
  ["DOT"] = {
    ELF = "Ã­ce",
    GOBLIN = "erosm",
    HUMAN = "catet",
    DWARF = "sacat"
  },
  ["CREATE"] = {
    ELF = "wene",
    GOBLIN = "sluda",
    HUMAN = "sekur",
    DWARF = "dÃ´bar"
  },
  ["POEM"] = {
    ELF = "rathÃ¨",
    GOBLIN = "sam",
    HUMAN = "oli",
    DWARF = "komut"
  },
  ["POETRY"] = {
    ELF = "pila",
    GOBLIN = "tastro",
    HUMAN = "saquar",
    DWARF = "dimshas"
  },
  ["POET"] = {
    ELF = "athifi",
    GOBLIN = "tozÃ»x",
    HUMAN = "pimra",
    DWARF = "olnen"
  },
  ["SCRIBE"] = {
    ELF = "kema",
    GOBLIN = "gusno",
    HUMAN = "dosla",
    DWARF = "tathur"
  },
  ["MONK"] = {
    ELF = "ete",
    GOBLIN = "oddosp",
    HUMAN = "emung",
    DWARF = "evud"
  },
  ["HERMIT"] = {
    ELF = "fari",
    GOBLIN = "ongral",
    HUMAN = "mothec",
    DWARF = "oshosh"
  },
  ["RECLUSE"] = {
    ELF = "Ã©niri",
    GOBLIN = "Ã¤stspub",
    HUMAN = "zinga",
    DWARF = "orstist"
  },
  ["NAME"] = {
    ELF = "sofi",
    GOBLIN = "osnuk",
    HUMAN = "ucim",
    DWARF = "kab"
  },
  ["LANGUAGE"] = {
    ELF = "yifa",
    GOBLIN = "xusplu",
    HUMAN = "ashthal",
    DWARF = "talul"
  },
  ["PHRASE"] = {
    ELF = "etani",
    GOBLIN = "obxog",
    HUMAN = "gido",
    DWARF = "sokan"
  },
  ["RHYME"] = {
    ELF = "ezo",
    GOBLIN = "osnung",
    HUMAN = "wisho",
    DWARF = "nanir"
  },
  ["RHYTHM"] = {
    ELF = "thÃ©ce",
    GOBLIN = "dost",
    HUMAN = "bortu",
    DWARF = "irid"
  },
  ["VERSE"] = {
    ELF = "nicana",
    GOBLIN = "ospog",
    HUMAN = "godan",
    DWARF = "tÃ¶gum"
  },
  ["DRUM VERB"] = {
    ELF = "ilila",
    GOBLIN = "smusmtÃ¤",
    HUMAN = "arad",
    DWARF = "asdÃ»g"
  },
  ["CREATURE"] = {
    ELF = "amu",
    GOBLIN = "los",
    HUMAN = "mos",
    DWARF = "mes"
  },
  ["SNAIL"] = {
    ELF = "limi",
    GOBLIN = "snuslÃ»",
    HUMAN = "copgur",
    DWARF = "nasod"
  },
  ["VINE"] = {
    ELF = "fewetha",
    GOBLIN = "alba",
    HUMAN = "gili",
    DWARF = "lemis"
  },
  ["SQUASH"] = {
    ELF = "thafe",
    GOBLIN = "assmo",
    HUMAN = "malstral",
    DWARF = "stukÃ³n"
  },
  ["NEVER"] = {
    ELF = "eramu",
    GOBLIN = "ustab",
    HUMAN = "usmo",
    DWARF = "nanoth"
  },
  ["DWELL"] = {
    ELF = "icice",
    GOBLIN = "lustu",
    HUMAN = "etus",
    DWARF = "kokeb"
  },
  ["HABIT"] = {
    ELF = "lathiru",
    GOBLIN = "snamusm",
    HUMAN = "tup",
    DWARF = "Ã³ruk"
  },
  ["CHEW"] = {
    ELF = "elethe",
    GOBLIN = "smumub",
    HUMAN = "mipbi",
    DWARF = "zursÃ¹l"
  },
  ["SWALLOW"] = {
    ELF = "thicera",
    GOBLIN = "nabok",
    HUMAN = "cocu",
    DWARF = "mozib"
  },
  ["DISEMBOWEL"] = {
    ELF = "eleri",
    GOBLIN = "spus",
    HUMAN = "cawcul",
    DWARF = "gorroth"
  },
  ["EVISCERATE"] = {
    ELF = "eve",
    GOBLIN = "slospka",
    HUMAN = "mogast",
    DWARF = "egstÃ¥k"
  },
  ["RAPID"] = {
    ELF = "ucuco",
    GOBLIN = "sposlÃ¢r",
    HUMAN = "beso",
    DWARF = "asÃ s"
  },
  ["MEDICINE"] = {
    ELF = "ifere",
    GOBLIN = "udam",
    HUMAN = "samas",
    DWARF = "zalstom"
  },
  ["HEAL"] = {
    ELF = "ipiro",
    GOBLIN = "nozam",
    HUMAN = "asla",
    DWARF = "ikal"
  },
  ["SELL"] = {
    ELF = "navise",
    GOBLIN = "zongsmo",
    HUMAN = "taram",
    DWARF = "esdor"
  },
  ["MARKET"] = {
    ELF = "omu",
    GOBLIN = "uxslux",
    HUMAN = "poshi",
    DWARF = "rilbet"
  },
  ["SLOW"] = {
    ELF = "cathine",
    GOBLIN = "agkud",
    HUMAN = "puwun",
    DWARF = "dezrem"
  },
  ["MIRE"] = {
    ELF = "mipo",
    GOBLIN = "zorsto",
    HUMAN = "moquu",
    DWARF = "sebshos"
  },
  ["ADMIRE"] = {
    ELF = "thitathi",
    GOBLIN = "agsmÃ´ng",
    HUMAN = "emsi",
    DWARF = "nebÃ©l"
  },
  ["DIRGE"] = {
    ELF = "Ã¨feni",
    GOBLIN = "udbod",
    HUMAN = "xusta",
    DWARF = "gethor"
  },
  ["LAMENT"] = {
    ELF = "manari",
    GOBLIN = "Ã¶spuk",
    HUMAN = "uwshe",
    DWARF = "ralÃ¢th"
  },
  ["FUNERAL"] = {
    ELF = "ufalo",
    GOBLIN = "lat",
    HUMAN = "sor",
    DWARF = "baros"
  },
  ["QUEST"] = {
    ELF = "elabe",
    GOBLIN = "osmod",
    HUMAN = "akul",
    DWARF = "iseth"
  },
  ["ADVENTURE"] = {
    ELF = "thela",
    GOBLIN = "musÃ¶r",
    HUMAN = "rithod",
    DWARF = "cenÃ¤th"
  },
  ["MOURN"] = {
    ELF = "alÃ©thi",
    GOBLIN = "Ã´mo",
    HUMAN = "ransa",
    DWARF = "leshal"
  },
  ["MORNING"] = {
    ELF = "rifa",
    GOBLIN = "smungras",
    HUMAN = "sabu",
    DWARF = "sanÃ¡d"
  },
  ["BULWARK"] = {
    ELF = "wina",
    GOBLIN = "ngolu",
    HUMAN = "buslon",
    DWARF = "rithzÃ¢m"
  },
  ["COSMOS"] = {
    ELF = "nora",
    GOBLIN = "sostrot",
    HUMAN = "ana",
    DWARF = "kordam"
  },
  ["ANGUISH"] = {
    ELF = "cifano",
    GOBLIN = "sasmok",
    HUMAN = "Ã±od",
    DWARF = "roldeth"
  },
  ["TAUT"] = {
    ELF = "maÃ¿u",
    GOBLIN = "solom",
    HUMAN = "espo",
    DWARF = "ugut"
  },
  ["DEIFY"] = {
    ELF = "sefa",
    GOBLIN = "nul",
    HUMAN = "shadu",
    DWARF = "arbost"
  },
  ["INFAMY"] = {
    ELF = "leÃ¿e",
    GOBLIN = "konab",
    HUMAN = "cogith",
    DWARF = "sedish"
  },
  ["MORTALITY"] = {
    ELF = "omiri",
    GOBLIN = "udun",
    HUMAN = "ejel",
    DWARF = "tadar"
  },
  ["IMMORTALITY"] = {
    ELF = "liwere",
    GOBLIN = "buspmu",
    HUMAN = "camu",
    DWARF = "azoth"
  },
  ["MORTIFY"] = {
    ELF = "minetha",
    GOBLIN = "stus",
    HUMAN = "ngojo",
    DWARF = "osresh"
  },
  ["OBEY"] = {
    ELF = "visela",
    GOBLIN = "ustog",
    HUMAN = "ceshca",
    DWARF = "eddud"
  },
  ["WORSHIPPER"] = {
    ELF = "lofi",
    GOBLIN = "ebe",
    HUMAN = "pabpath",
    DWARF = "artum"
  },
  ["RIDDLE HOLES"] = {
    ELF = "wile",
    GOBLIN = "ospgu",
    HUMAN = "gigol",
    DWARF = "dallith"
  },
  ["DWELLING"] = {
    ELF = "yirÃ³",
    GOBLIN = "musp",
    HUMAN = "odda",
    DWARF = "siknug"
  },
  ["DISEMBOWELMENT"] = {
    ELF = "thine",
    GOBLIN = "aspna",
    HUMAN = "awthrar",
    DWARF = "vashzud"
  },
  ["EVISCERATION"] = {
    ELF = "abecu",
    GOBLIN = "snosno",
    HUMAN = "esxac",
    DWARF = "ngilok"
  },
  ["HEALING"] = {
    ELF = "reni",
    GOBLIN = "ospmuz",
    HUMAN = "onbir",
    DWARF = "ilon"
  },
  ["ADMIRATION"] = {
    ELF = "awe",
    GOBLIN = "uzsmu",
    HUMAN = "lami",
    DWARF = "Ã¬lud"
  },
  ["CONFLICT"] = {
    ELF = "vesifa",
    GOBLIN = "uzo",
    HUMAN = "sesta",
    DWARF = "gemesh"
  },
  ["ATTACK"] = {
    ELF = "irithe",
    GOBLIN = "umuz",
    HUMAN = "nashra",
    DWARF = "rashgur"
  },
  ["ONSLAUGHT"] = {
    ELF = "palÃ³thi",
    GOBLIN = "utu",
    HUMAN = "gencesh",
    DWARF = "mothdast"
  },
  ["TREE"] = {
    ELF = "thelire",
    GOBLIN = "tonspe",
    HUMAN = "akan",
    DWARF = "dÃ¡k"
  },
  ["AMBER"] = {
    ELF = "ilÃ­",
    GOBLIN = "rud",
    HUMAN = "kuppo",
    DWARF = "thukkan"
  },
  ["AMETHYST"] = {
    ELF = "fece",
    GOBLIN = "exost",
    HUMAN = "zebna",
    DWARF = "alron"
  },
  ["AQUA"] = {
    ELF = "nayidi",
    GOBLIN = "ngospngor",
    HUMAN = "boha",
    DWARF = "ungÃ²b"
  },
  ["AQUAMARINE"] = {
    ELF = "Ã¿alÃ¹mi",
    GOBLIN = "ekÃ»ng",
    HUMAN = "tihsa",
    DWARF = "Ãºtost"
  },
  ["GRAY"] = {
    ELF = "aso",
    GOBLIN = "bÃ¶su",
    HUMAN = "zido",
    DWARF = "bel"
  },
  ["AUBURN"] = {
    ELF = "Ã©do",
    GOBLIN = "xadel",
    HUMAN = "gusa",
    DWARF = "sanus"
  },
  ["AZURE"] = {
    ELF = "naquifa",
    GOBLIN = "ongngu",
    HUMAN = "edlal",
    DWARF = "kithÃ¤l"
  },
  ["BEIGE"] = {
    ELF = "queci",
    GOBLIN = "uxgol",
    HUMAN = "theÃ±ic",
    DWARF = "theb"
  },
  ["BRASS"] = {
    ELF = "irÃ¬ci",
    GOBLIN = "orbuk",
    HUMAN = "athod",
    DWARF = "konos"
  },
  ["BROWN"] = {
    ELF = "bideÃ¿e",
    GOBLIN = "urso",
    HUMAN = "tasar",
    DWARF = "neb"
  },
  ["BUFF"] = {
    ELF = "mitho",
    GOBLIN = "nukso",
    HUMAN = "seÃ±id",
    DWARF = "itred"
  },
  ["SIENNA"] = {
    ELF = "licele",
    GOBLIN = "ugsmu",
    HUMAN = "rossi",
    DWARF = "ecosh"
  },
  ["UMBER"] = {
    ELF = "rabe",
    GOBLIN = "aluz",
    HUMAN = "shedosh",
    DWARF = "cegol"
  },
  ["CARDINAL_COLOR"] = {
    ELF = "Ã¬leyo",
    GOBLIN = "somspu",
    HUMAN = "shigo",
    DWARF = "luthoz"
  },
  ["CARMINE"] = {
    ELF = "venevu",
    GOBLIN = "suspot",
    HUMAN = "buzÃ±ith",
    DWARF = "thastith"
  },
  ["CERULEAN"] = {
    ELF = "ife",
    GOBLIN = "kÃ´snag",
    HUMAN = "rosced",
    DWARF = "remang"
  },
  ["CHARCOAL"] = {
    ELF = "Ã¨to",
    GOBLIN = "stuza",
    HUMAN = "casast",
    DWARF = "athser"
  },
  ["CHARTREUSE"] = {
    ELF = "etÃ¬thi",
    GOBLIN = "Ã´d",
    HUMAN = "erquin",
    DWARF = "ngusham"
  },
  ["CHESTNUT"] = {
    ELF = "bisi",
    GOBLIN = "ukad",
    HUMAN = "cubra",
    DWARF = "gingik"
  },
  ["CHOCOLATE"] = {
    ELF = "lifu",
    GOBLIN = "slastda",
    HUMAN = "molcet",
    DWARF = "rangab"
  },
  ["CINNAMON"] = {
    ELF = "titha",
    GOBLIN = "luzso",
    HUMAN = "ronu",
    DWARF = "kontuth"
  },
  ["COBALT"] = {
    ELF = "mepu",
    GOBLIN = "smun",
    HUMAN = "bote",
    DWARF = "letmos"
  },
  ["INDIGO"] = {
    ELF = "tici",
    GOBLIN = "mobÃ´t",
    HUMAN = "kakthril",
    DWARF = "mishim"
  },
  ["OLIVE"] = {
    ELF = "naye",
    GOBLIN = "dum",
    HUMAN = "lunda",
    DWARF = "losush"
  },
  ["PINK"] = {
    ELF = "divama",
    GOBLIN = "dokem",
    HUMAN = "itlip",
    DWARF = "othbem"
  },
  ["SCARLET"] = {
    ELF = "ecira",
    GOBLIN = "elsmot",
    HUMAN = "thecek",
    DWARF = "bÃªngeng"
  },
  ["TAN"] = {
    ELF = "esleci",
    GOBLIN = "sak",
    HUMAN = "dalic",
    DWARF = "lasgan"
  },
  ["ECRU"] = {
    ELF = "mibeni",
    GOBLIN = "oxgu",
    HUMAN = "runi",
    DWARF = "utal"
  },
  ["EMERALD"] = {
    ELF = "thofala",
    GOBLIN = "taxasm",
    HUMAN = "hehan",
    DWARF = "sedur"
  },
  ["FLAX"] = {
    ELF = "quithe",
    GOBLIN = "nonÃ»",
    HUMAN = "cegad",
    DWARF = "engig"
  },
  ["FUCHSIA"] = {
    ELF = "eceri",
    GOBLIN = "slokde",
    HUMAN = "gicthosm",
    DWARF = "sunggor"
  },
  ["GOLDENROD"] = {
    ELF = "diwi",
    GOBLIN = "ostrum",
    HUMAN = "xaddul",
    DWARF = "thistun"
  },
  ["HELIOTROPE"] = {
    ELF = "aniso",
    GOBLIN = "Ã´ko",
    HUMAN = "cingshu",
    DWARF = "kÃ¶shdes"
  },
  ["LAVENDER"] = {
    ELF = "inile",
    GOBLIN = "ume",
    HUMAN = "deshsul",
    DWARF = "ngefel"
  },
  ["BLUSH"] = {
    ELF = "veri",
    GOBLIN = "aslan",
    HUMAN = "doÃ±as",
    DWARF = "umer"
  },
  ["LEMON"] = {
    ELF = "thicawe",
    GOBLIN = "gokgo",
    HUMAN = "gebdum",
    DWARF = "uleb"
  },
  ["LILAC"] = {
    ELF = "meÃ¿i",
    GOBLIN = "dastbu",
    HUMAN = "shal",
    DWARF = "nÃ¡shas"
  },
  ["LIME"] = {
    ELF = "quidole",
    GOBLIN = "xar",
    HUMAN = "vuli",
    DWARF = "rÃ´mab"
  },
  ["MAHOGANY"] = {
    ELF = "enefi",
    GOBLIN = "stusmex",
    HUMAN = "quoshas",
    DWARF = "sezom"
  },
  ["MAROON_COLOR"] = {
    ELF = "fanemÃ­",
    GOBLIN = "stÃ¶tba",
    HUMAN = "athru",
    DWARF = "shashdon"
  },
  ["MAUVE"] = {
    ELF = "thavetha",
    GOBLIN = "soxor",
    HUMAN = "poreb",
    DWARF = "mÃ«bnith"
  },
  ["TAUPE"] = {
    ELF = "Ã§efetha",
    GOBLIN = "stasna",
    HUMAN = "upril",
    DWARF = "kÃ¡n"
  },
  ["MINT"] = {
    ELF = "mithama",
    GOBLIN = "nox",
    HUMAN = "quaka",
    DWARF = "gitnuk"
  },
  ["MOSS"] = {
    ELF = "vema",
    GOBLIN = "ozosm",
    HUMAN = "zih",
    DWARF = "daros"
  },
  ["OCHRE"] = {
    ELF = "acathÃ³",
    GOBLIN = "alro",
    HUMAN = "segok",
    DWARF = "nokim"
  },
  ["ORANGE"] = {
    ELF = "Ã¿are",
    GOBLIN = "tustong",
    HUMAN = "omthu",
    DWARF = "mostib"
  },
  ["PERIWINKLE"] = {
    ELF = "fira",
    GOBLIN = "ngusna",
    HUMAN = "xiza",
    DWARF = "thethrus"
  },
  ["PLUM"] = {
    ELF = "bele",
    GOBLIN = "sluspen",
    HUMAN = "ube",
    DWARF = "kagmel"
  },
  ["PUCE"] = {
    ELF = "eveta",
    GOBLIN = "omku",
    HUMAN = "zepboc",
    DWARF = "bidnoz"
  },
  ["PUMPKIN"] = {
    ELF = "peve",
    GOBLIN = "rezsput",
    HUMAN = "munosh",
    DWARF = "elbost"
  },
  ["RUSSET"] = {
    ELF = "cÃ­vira",
    GOBLIN = "unum",
    HUMAN = "ubhuth",
    DWARF = "oten"
  },
  ["SAFFRON"] = {
    ELF = "ethithi",
    GOBLIN = "ongox",
    HUMAN = "shezpa",
    DWARF = "ushdish"
  },
  ["SEPIA"] = {
    ELF = "osume",
    GOBLIN = "xutzest",
    HUMAN = "theh",
    DWARF = "kitung"
  },
  ["TEAL"] = {
    ELF = "wimo",
    GOBLIN = "astga",
    HUMAN = "muwi",
    DWARF = "nubam"
  },
  ["TURQUOISE"] = {
    ELF = "anice",
    GOBLIN = "galu",
    HUMAN = "kiÃ±Ã¡",
    DWARF = "onget"
  },
  ["VERMILION"] = {
    ELF = "asÃ¨le",
    GOBLIN = "ostrob",
    HUMAN = "aszed",
    DWARF = "dÃ«ngstam"
  },
  ["PATH"] = {
    ELF = "alÃ­",
    GOBLIN = "snust",
    HUMAN = "anur",
    DWARF = "nimar"
  },
  ["THREAT"] = {
    ELF = "uce",
    GOBLIN = "olgo",
    HUMAN = "cihir",
    DWARF = "gelut"
  },
  ["WARNING"] = {
    ELF = "seti",
    GOBLIN = "nusta",
    HUMAN = "gistri",
    DWARF = "nisÃ»n"
  },
  ["FATE"] = {
    ELF = "aquiya",
    GOBLIN = "rustu",
    HUMAN = "sutar",
    DWARF = "tarem"
  },
  ["DESTINY"] = {
    ELF = "cadeni",
    GOBLIN = "lusmza",
    HUMAN = "tetha",
    DWARF = "nam"
  },
  ["HORROR"] = {
    ELF = "nesÃ¨ne",
    GOBLIN = "dang",
    HUMAN = "vuthe",
    DWARF = "kozoth"
  },
  ["LITTLE"] = {
    ELF = "Ã§oka",
    GOBLIN = "elu",
    HUMAN = "istel",
    DWARF = "tokmek"
  },
  ["EARLY"] = {
    ELF = "anafa",
    GOBLIN = "snexosp",
    HUMAN = "rashed",
    DWARF = "ed"
  },
  ["LATE"] = {
    ELF = "cÃºthete",
    GOBLIN = "ukus",
    HUMAN = "cuthu",
    DWARF = "et"
  },
  ["LIFE"] = {
    ELF = "eniwa",
    GOBLIN = "stÃ»mÃ¶",
    HUMAN = "kimen",
    DWARF = "thunen"
  },
  ["CHEESE"] = {
    ELF = "fetha",
    GOBLIN = "ursus",
    HUMAN = "anig",
    DWARF = "shokmug"
  },
  ["FIGURE_OBJECT"] = {
    ELF = "icaro",
    GOBLIN = "spospra",
    HUMAN = "udi",
    DWARF = "vutok"
  },
  ["HOPE"] = {
    ELF = "befÃ­tha",
    GOBLIN = "osmost",
    HUMAN = "dana",
    DWARF = "zanos"
  },
  ["BODY"] = {
    ELF = "thite",
    GOBLIN = "ured",
    HUMAN = "shalo",
    DWARF = "torad"
  },
  ["WALK"] = {
    ELF = "bÃ­rare",
    GOBLIN = "gobum",
    HUMAN = "oma",
    DWARF = "berdan"
  },
  ["HOUR"] = {
    ELF = "ece",
    GOBLIN = "songob",
    HUMAN = "ocba",
    DWARF = "nal"
  },
  ["SIT"] = {
    ELF = "direbo",
    GOBLIN = "kuklur",
    HUMAN = "aslap",
    DWARF = "mosol"
  },
  ["MOMENT"] = {
    ELF = "tharo",
    GOBLIN = "tuzngag",
    HUMAN = "mistir",
    DWARF = "othduk"
  },
  ["BEAUTY"] = {
    ELF = "alathÃ¨",
    GOBLIN = "ukkar",
    HUMAN = "sattha",
    DWARF = "kinem"
  },
  ["JUDGE"] = {
    ELF = "afuni",
    GOBLIN = "amul",
    HUMAN = "Ã±or",
    DWARF = "zatthud"
  },
  ["WISH"] = {
    ELF = "ilifa",
    GOBLIN = "xoku",
    HUMAN = "quosa",
    DWARF = "nabÃ¥r"
  },
  ["RESPECT"] = {
    ELF = "milÃ¹",
    GOBLIN = "ozgÃ«l",
    HUMAN = "medon",
    DWARF = "rirnÃ¶l"
  },
  ["MARK"] = {
    ELF = "ilefi",
    GOBLIN = "stam",
    HUMAN = "kesp",
    DWARF = "lised"
  },
  ["HEAVY"] = {
    ELF = "themeno",
    GOBLIN = "seg",
    HUMAN = "thogsloc",
    DWARF = "danman"
  },
  ["TRIAL"] = {
    ELF = "fÃ³lÃ¨thi",
    GOBLIN = "mÃ¶x",
    HUMAN = "wure",
    DWARF = "nirkÃºn"
  },
  ["PRACTICE"] = {
    ELF = "mefeye",
    GOBLIN = "nosbu",
    HUMAN = "dopod",
    DWARF = "mubun"
  },
  ["END"] = {
    ELF = "bicana",
    GOBLIN = "xano",
    HUMAN = "zuso",
    DWARF = "lushÃ´n"
  },
  ["START"] = {
    ELF = "nesa",
    GOBLIN = "aspngo",
    HUMAN = "tad",
    DWARF = "kot"
  },
  ["BEGIN"] = {
    ELF = "ricÃ¬",
    GOBLIN = "uslÃ´x",
    HUMAN = "dujan",
    DWARF = "ritan"
  },
  ["BIRTH"] = {
    ELF = "Ã¿emi",
    GOBLIN = "egu",
    HUMAN = "onru",
    DWARF = "nÃ³ton"
  },
  ["LEARN"] = {
    ELF = "ridethe",
    GOBLIN = "sobus",
    HUMAN = "cando",
    DWARF = "turel"
  },
  ["MISCHIEF"] = {
    ELF = "masi",
    GOBLIN = "xumxu",
    HUMAN = "quesh",
    DWARF = "cemosh"
  },
  ["WISDOM"] = {
    ELF = "thadayi",
    GOBLIN = "zare",
    HUMAN = "mospar",
    DWARF = "dosÃ®m"
  },
  ["KNOW"] = {
    ELF = "Ã­cena",
    GOBLIN = "strag",
    HUMAN = "agal",
    DWARF = "musar"
  },
  ["KNOWLEDGE"] = {
    ELF = "ipeÃ¿a",
    GOBLIN = "amos",
    HUMAN = "fedem",
    DWARF = "misttar"
  },
  ["CRACK"] = {
    ELF = "fÃ­ra",
    GOBLIN = "kol",
    HUMAN = "emat",
    DWARF = "obot"
  },
  ["SHATTER"] = {
    ELF = "wabe",
    GOBLIN = "usnem",
    HUMAN = "throm",
    DWARF = "baktus"
  },
  ["LEAP"] = {
    ELF = "thitÃ­",
    GOBLIN = "stekug",
    HUMAN = "kupek",
    DWARF = "tagÃ¹z"
  },
  ["JUMP"] = {
    ELF = "efami",
    GOBLIN = "stoxus",
    HUMAN = "itni",
    DWARF = "mÃ¢tzang"
  },
  ["DIVE"] = {
    ELF = "fayoba",
    GOBLIN = "lustot",
    HUMAN = "odi",
    DWARF = "shoduk"
  },
  ["VAULT VERB"] = {
    ELF = "eÃ¿e",
    GOBLIN = "xagnom",
    HUMAN = "zop",
    DWARF = "ronstiz"
  },
  ["VAULT PLACE"] = {
    ELF = "thenaca",
    GOBLIN = "Ã¶tak",
    HUMAN = "pamnot",
    DWARF = "ubbul"
  },
  ["TREASURY"] = {
    ELF = "thenelÃ¬",
    GOBLIN = "uzto",
    HUMAN = "somlis",
    DWARF = "zutthan"
  },
  ["BETRAY"] = {
    ELF = "slerima",
    GOBLIN = "tÃ´ng",
    HUMAN = "zewoth",
    DWARF = "oshnÃ¯l"
  },
  ["TREASON"] = {
    ELF = "pÃ³mila",
    GOBLIN = "uluz",
    HUMAN = "tixom",
    DWARF = "ushal"
  },
  ["REASON"] = {
    ELF = "rayo",
    GOBLIN = "xonzom",
    HUMAN = "kabÃ¡r",
    DWARF = "ograd"
  },
  ["SQUAT"] = {
    ELF = "quequava",
    GOBLIN = "ebro",
    HUMAN = "smoro",
    DWARF = "tumos"
  },
  ["FESTIVAL"] = {
    ELF = "omÃ­va",
    GOBLIN = "Ãªzslust",
    HUMAN = "raqui",
    DWARF = "korsid"
  },
  ["COMPANY"] = {
    ELF = "famari",
    GOBLIN = "obeng",
    HUMAN = "thranan",
    DWARF = "kÃ¢tad"
  }
}

-- =========================================================================

-- Repair double-encoded UTF-8 in dictionary values (CP437->UTF-8 applied twice).
-- Must run once at load time, before any lookup or display uses the table.
local function fix_mojibake(s)
    if type(s) ~= 'string' then return s end
    local bytes = {}
    for _, cp in utf8.codes(s) do
        if cp > 0xFF then return s end
        bytes[#bytes+1] = string.char(cp)
    end
    local raw = table.concat(bytes)
    if is_valid_utf8(raw) then return raw end
    return s
end

for _, races in pairs(LANGUAGE_DICT) do
    for r, v in pairs(races) do
        races[r] = fix_mojibake(v)
    end
end

-- Normalize a race token returned by getRaceNameById into a known race key.
local function normalize_race(token)
    if not token then return 'UNKNOWN' end
    local up = tostring(token):upper()
    for known in pairs(RACE_COLORS) do
        if up == known or up:find(known, 1, true) then
            return known
        end
    end
    return token
end

local UTF8_UPPER_2B = {}
for b = 160, 190 do
    if b ~= 183 then
        UTF8_UPPER_2B['\195' .. string.char(b)] = '\195' .. string.char(b - 32)
    end
end
UTF8_UPPER_2B['\195\191'] = '\197\174' -- ÿ -> Ÿ

local function capitalize_first(s)
    if type(s) ~= 'string' or s == '' then return s end
    if s:match('^[a-z]') then return s:sub(1, 1):upper() .. s:sub(2) end
    local up2 = UTF8_UPPER_2B[s:sub(1, 2)]
    if up2 then return up2 .. s:sub(3) end
    local ok, out = pcall(function()
        if utf8 and utf8.codepoint and utf8.char then
            local cp = utf8.codepoint(s, 1)
            if cp >= 97 and cp <= 122 then
                return string.char(cp - 32) .. s:sub((utf8.offset(s, 2) or #s + 1))
            end
        end
    end)
    return (ok and out) or s
end

local UTF8_LOWER_2B = {}
for b = 128, 158 do
    if b ~= 151 then
        UTF8_LOWER_2B['\195' .. string.char(b)] = '\195' .. string.char(b + 32)
    end
end
UTF8_LOWER_2B['\197\174'] = '\195\191' -- Ÿ -> ÿ

local function utf8_lower(s)
    s = to_utf8(tostring(s or ''))
    local out = s:gsub('([\195\197][\128-\191])', function(seq)
        return UTF8_LOWER_2B[seq] or seq
    end)
    return out:lower()
end

local function normalize_lookup_key(s)
    s = utf8_lower(s)
    s = s:gsub('^%s+', ''):gsub('%s+$', '')
    return s
end

-- Build reverse lookup: REVERSE_DICT[RACE][foreign_word_lower] = english_word_lower
local REVERSE_DICT = {}
for english_word, race_map in pairs(LANGUAGE_DICT) do
    if type(race_map) == 'table' then
        for race_key, foreign_word in pairs(race_map) do
            local r = normalize_race(race_key)
            local fk = normalize_lookup_key(foreign_word)
            if fk ~= '' then
                REVERSE_DICT[r] = REVERSE_DICT[r] or {}
				if not REVERSE_DICT[r][fk] then
					REVERSE_DICT[r][fk] = tostring(english_word):lower()
				end
            end
        end
    end
end


local function translate_instrument_name(name, race)
    if type(name) ~= 'string' or name == '' then return '' end
    local r = normalize_race(race)
    local race_map = REVERSE_DICT[r]
    if not race_map then return '' end

    local translated_any = false
    local out = name:gsub("[%a\128-\255]+", function(tok)
        local key = normalize_lookup_key(tok)
        local eng = race_map[key]
        if eng then
            translated_any = true
            return capitalize_first(eng)
        end
        return tok
    end)

    if not translated_any then return '' end
    return capitalize_first(out)
end

local function get_instrument_type(inst)
    local skill = safe(function() return inst.music_skill end)
    if skill == nil then return 'Unknown' end

    local name = safe(function() return df.job_skill[skill] end)
    if not name then return 'Unknown' end

    name = tostring(name):upper()
    if name:find('KEYBOARD') then return 'Keyboard' end
    if name:find('STRINGED') then return 'Stringed' end
    if name:find('WIND') then return 'Wind' end
    if name:find('PERCUSSION') then return 'Percussion' end
    return 'Unknown'
end

local function get_instrument_name(inst)
    local raw = safe(function() return inst.name end)
    local n = raw
    if type(n) ~= 'string' or n == '' then
        if raw ~= nil then
            local translated = safe(function()
                return dfhack.translation.translateName(raw, true)
            end)
            if translated and translated ~= '' then n = translated end
            if type(n) ~= 'string' or n == '' then
                local native = safe(function()
                    return dfhack.translation.translateName(raw, false)
                end)
                if native and native ~= '' then n = native end
            end
        end
    end
    if type(n) ~= 'string' or n == '' then return '(unnamed instrument)' end
    return capitalize_first(to_utf8(n))
end

local function get_instrument_description(inst)
    local d = safe(function() return inst.description end)
    if type(d) == 'string' and d ~= '' then return d end
    return ''
end

local SUBTYPES = {
    keyboard = {
        { 'Organ', { 'pipes' } },
        { 'Bell keyboard', { 'bells' } },
        { 'String keyboard', { 'strings' } },
        { 'Reed keyboard', { 'reeds' } },
    },
    stringed = {
        { 'Necked', { 'neck' } },
        { 'Yoked', { 'yoke' } },
        { 'Framed', { 'frame' } },
        { 'Body stringed', { 'sound chest' } },
    },
    wind = {
        { 'Bagpipe', { 'bag' } },
        { 'Free reed', { 'wind chest' } },
        { 'Multiple pipes', { 'pipes' } },
        { 'Horn', { 'horn' } },
    },
    percussion = {
        { 'Drum', { 'drum' } },
        { 'Block', { 'block' } },
        { 'Chime', { 'chime' } },
        { 'Ring', { 'ring' } },
        { 'Bowl', { 'bowl' } },
        { 'Triangle', { 'triangle' } },
        { 'Bar', { 'bar' } },
        { 'Bell', { 'bell' } },
    },
}

local function recognize_subtype(category, description)
    category = (category or ''):lower()
    local candidates = SUBTYPES[category]
    description = (description or ''):lower()
    if not candidates then return 'Unknown' end

    for _, subtype in ipairs(candidates) do
        for _, keyword in ipairs(subtype[2]) do
            local escaped = keyword:gsub('([^%w])', '%%%1')
            if description:match('%f[%a]' .. escaped .. 's?%f[%A]') then
                return subtype[1]
            end
        end
    end
    if category == 'stringed' then return 'Body stringed' end
    if category == 'wind' then return 'Individual tube' end
    return 'Unknown'
end

local SCOPES = {
    'tiny hand-held', 'small hand-held', 'large hand-held', 'mid-size hand-held',
    'mid-size stationary', 'large stationary', 'huge stationary',
}

local function get_scope(desc)
    local first_sentence = (desc:match('^[^.!?]*') or ''):lower()
    for _, scope in ipairs(SCOPES) do
        local pattern = scope:gsub('%-', '%%-')
        if first_sentence:find('%f[%a]' .. pattern .. '%f[^%a]') then
            return scope
        end
    end
    return 'Unknown'
end

-- Pitch range: "X.XX oct (min/max)" from raw cents values.
local function get_pitch_range(inst)
    local lo = safe(function() return inst.pitch_range_min end)
    local hi = safe(function() return inst.pitch_range_max end)
    if lo == nil or hi == nil then return '' end
    return ('%.2f oct (%d/%d)'):format((hi - lo) / 1200, lo, hi)
end

local BULLET_PREFIXES = {
    '\226\151\139', '\226\151\166', '\226\128\162', '\194\183',
    '\226\136\153', '\226\151\143', '\226\150\160', '\226\150\161',
    '- ', '* ',
}

local MATERIAL_WORDS = {
    'metal', 'stone', 'wood', 'wooden', 'bone', 'ceramic',
    'glass', 'leather', 'cloth', 'silk', 'yarn', 'ivory',
    'shell', 'horn', 'amber', 'coral', 'wax', 'clay',
}

local MATERIAL_DISPLAY = {
    wooden = 'Wood',
}

local MAIN_BODY_PIECES = {
    ['body']        = true,
    ['chest']       = true,
    ['wind chest']  = true,
    ['sound-chest'] = true,
    ['sound chest'] = true,
    ['case']        = true,
    ['console']     = true,
}

local PIECE_SYNONYMS = {
    string   = { 'stringed' },
    strings  = { 'stringed' },
}

local function normalize_material_word(word)
    local lower = word:lower()
    if MATERIAL_DISPLAY[lower] then return MATERIAL_DISPLAY[lower] end
    return capitalize_first(lower)
end

local function colorize_material_label(mat)
    local hex = MATERIAL_COLORS[mat]
    if not hex then return mat end
    return '@@MAT:' .. hex .. ':' .. mat .. '@@'
end

local function format_materials_colored(mats)
    local colored = {}
    for _, m in ipairs(mats) do
        colored[#colored + 1] = colorize_material_label(m)
    end
    return table.concat(colored, ', ')
end

local function strip_bullet_prefix(s)
    s = to_utf8(s):gsub('^[%s\t]+', '')
    for _, p in ipairs(BULLET_PREFIXES) do
        if s:sub(1, #p) == p then s = s:sub(#p + 1):gsub('^[%s\t]+', '') end
    end
    return capitalize_first(s)
end

local function format_piece_label(p, idx)
    if p == nil then return nil end
    if type(p) ~= 'userdata' and type(p) ~= 'table' then return strip_bullet_prefix(p) end

    local name = safe(function() return p.name end)
    if type(name) == 'string' and name ~= '' then return strip_bullet_prefix(name) end

    local piece_type = safe(function() return p.type end)
    if piece_type ~= nil then
        local enum_name = safe(function()
            return df.instrument_piece_type and df.instrument_piece_type[piece_type]
        end)
        return enum_name and capitalize_first(tostring(enum_name):lower()) or tostring(piece_type)
    end
    return ('Piece %d'):format(idx)
end

local function collect_pieces(pieces_vec)
    local items, seen = {}, {}
    local function try_add(p, idx)
        if p == nil then return end
        local k = tostring(p)
        if seen[k] then return end
        seen[k] = true
        local label = format_piece_label(p, idx)
        if label and label ~= '' then items[#items + 1] = label end
    end
    local n = safe(function() return #pieces_vec end) or 0
    for i = 0, n do try_add(safe(function() return pieces_vec[i] end), i) end
    for i, p in ipairs(pieces_vec) do try_add(p, i) end
    return items
end

local function inflect_word(w)
    local out = { w }
    if w:match('ies$') then
        out[#out + 1] = w:sub(1, -4) .. 'y'
    elseif w:match('es$') then
        out[#out + 1] = w:sub(1, -3)
    elseif w:match('s$') and #w > 3 then
        out[#out + 1] = w:sub(1, -2)
    end
    if w:match('y$') and not w:match('[aeiou]y$') then
        out[#out + 1] = w:sub(1, -2) .. 'ies'
    else
        out[#out + 1] = w .. 's'
    end
    return out
end

-- Build candidate phrases for multi-word piece names like "Melody pipe" / "Drone pipe".
local function piece_phrase_variants(label)
    local lower = label:lower():gsub('%s+', ' ')
    local words = {}
    for w in lower:gmatch('[a-z]+') do words[#words + 1] = w end
    if #words == 0 then return {} end

    local last_forms = inflect_word(words[#words])
    local variants = {}
    local seen = {}

    local function add(s)
        if not seen[s] then
            seen[s] = true
            variants[#variants + 1] = s
        end
    end

    -- Full phrase with singular/plural head noun (e.g. "melody pipe", "melody pipes")
    for _, lf in ipairs(last_forms) do
        local copy = {}
        for i = 1, #words - 1 do copy[i] = words[i] end
        copy[#words] = lf
        add(table.concat(copy, ' '))
    end

    -- Synonyms / DF prose aliases (e.g. "blowpipe" -> "pipe"/"pipes", "string" -> "stringed")
    local syn = PIECE_SYNONYMS[lower]
    if syn then
        for _, s in ipairs(syn) do add(s) end
    end

    -- Also allow head noun alone as a secondary fallback
    for _, lf in ipairs(last_forms) do
        add(lf)
    end

    return variants
end

local function escape_pattern(s)
    return (s:gsub('[%(%)%.%%%+%-%*%?%[%]%^%$]', '%%%1'))
end

local function collect_material_hits(text)
    local hits = {}
    for _, mat in ipairs(MATERIAL_WORDS) do
        local mat_pat = escape_pattern(mat)
        local display_mat = normalize_material_word(mat)
        local init = 1
        while true do
            local s, e = text:find('%f[%a]' .. mat_pat .. '%f[^%a]', init)
            if not s then break end
            hits[#hits + 1] = { mat = display_mat, s = s, e = e }
            init = e + 1
        end
    end
    table.sort(hits, function(a, b) return a.s < b.s end)
    return hits
end

local function extract_main_body_material(text, mat_hits)
    for _, h in ipairs(mat_hits) do
        local window = text:sub(h.e + 1, math.min(#text, h.e + 32))
        if window:match('^%s+musical%s+instrument%f[^%a]')
            or window:match('^%s+percussion%s+instrument%f[^%a]')
            or window:match('^%s+wind%s+instrument%f[^%a]')
            or window:match('^%s+stringed%s+instrument%f[^%a]') then
            return h.mat
        end
    end
    return nil
end

local function extract_body_material(text, mat_hits)
    for _, h in ipairs(mat_hits) do
        local window = text:sub(h.e + 1, math.min(#text, h.e + 20))
        if window:match('^%s+body%f[^%a]') then
            return h.mat
        end
    end
    return nil
end

-- Matches horn exceptions like "curved glass horn" / "looping metal horn".
local function extract_horn_material(text, mat_hits)
    for _, h in ipairs(mat_hits) do
        local window = text:sub(h.e + 1, math.min(#text, h.e + 24))
        if window:match('^%s+horn%f[^%a]') then
            return h.mat
        end
    end
    return nil
end

-- Matches percussion exceptions like "It consists of a bone triangle / metal bar / metal block."
local function extract_consists_of_material(text, mat_hits)
    local cons_start = text:find('it%s+consists%s+of%s+')
    if not cons_start then return nil, nil end
    local sent_end = text:find('%.', cons_start) or #text
    for _, h in ipairs(mat_hits) do
        if h.s >= cons_start and h.e <= sent_end then
            local noun = text:sub(h.e + 1, sent_end):match('^%s+([a-z]+)%f[^%a]')
            if noun then
                return h.mat, capitalize_first(noun)
            end
        end
    end
    return nil, nil
end

-- Matches single-piece wind descriptions like "consisting of five adjacent conical stone pipes."
local function extract_consisting_of_pipes_material(text, mat_hits)
    local cons_start = text:find('consisting%s+of%s+')
    if not cons_start then return nil, nil end
    local sent_end = text:find('%.', cons_start) or #text
    for _, h in ipairs(mat_hits) do
        if h.s >= cons_start and h.e <= sent_end then
            local noun = text:sub(h.e + 1, sent_end):match('^%s+(pipes?)%f[^%a]')
            if noun then
                local display_noun = (noun == 'pipe') and 'Pipe' or 'Pipes'
                return h.mat, display_noun
            end
        end
    end
    return nil, nil
end

local function extract_piece_materials_from_desc(items, desc)
    if type(desc) ~= 'string' or desc == '' then return items end
    local text = to_utf8(desc):lower():gsub('%s+', ' ')
    local mat_hits = collect_material_hits(text)

    local main_body_mat = extract_main_body_material(text, mat_hits)
    local body_mat = extract_body_material(text, mat_hits)

    local out = {}
    for _, label in ipairs(items) do
        local variants = piece_phrase_variants(label)
        local lower_label = label:lower():gsub('%s+', ' ')
        local found_mats = {}
        local seen_mats = {}

        local function add_mat(m)
            if m and not seen_mats[m] then
                seen_mats[m] = true
                found_mats[#found_mats + 1] = m
            end
        end

        -- 1) Exact / multi-word phrase match: "<mat> [up to 2 words] <melody pipe(s)>"
        for _, phrase in ipairs(variants) do
            if phrase:find(' ', 1, true) then
                local phrase_pat = escape_pattern(phrase):gsub(' ', '%%s+')
                for _, h in ipairs(mat_hits) do
                    local window = text:sub(h.e + 1, math.min(#text, h.e + 48))
                    if window:match('^%s+' .. phrase_pat .. '%f[^%a]')
                        or window:match('^%s+[%a%-]+%s+' .. phrase_pat .. '%f[^%a]')
                        or window:match('^%s+[%a%-]+%s+[%a%-]+%s+' .. phrase_pat .. '%f[^%a]') then
                        add_mat(h.mat)
                    end
                end
            end
        end

        -- 2) Fallback: single head-noun / hyphenated compound ("metal pipes", "metal-stringed")
        if #found_mats == 0 then
            for _, tok in ipairs(variants) do
                if not tok:find(' ', 1, true) then
                    local tok_pat = escape_pattern(tok)
                    for _, h in ipairs(mat_hits) do
                        local window = text:sub(h.e + 1, math.min(#text, h.e + 24))
                        if window:match('^%s+' .. tok_pat .. '%f[^%a]')
                            or window:match('^%-' .. tok_pat .. '%f[^%a]') then
                            add_mat(h.mat)
                        end
                    end
                end
            end
        end

        -- 3) Main-body fallback for body / chest / wind chest / sound-chest / case / console
        if #found_mats == 0 and MAIN_BODY_PIECES[lower_label] then
            local fallback_mat = main_body_mat
            if lower_label == 'sound-chest' or lower_label == 'sound chest' then
                fallback_mat = body_mat or main_body_mat
            end
            if fallback_mat then
                add_mat(fallback_mat)
            end
        end

        if #found_mats > 0 then
            out[#out + 1] = ('%s (%s)'):format(label, format_materials_colored(found_mats))
        else
            out[#out + 1] = label
        end
    end

    return out
end

-- =========================================================================
-- Raw-data fallback for materials, used when the description doesn't say.
-- Every itemdef carries *_MAT flags; each separately built piece of an
-- instrument is a tool itemdef with id "<instrument id>_<PIECE>".
local FLAG_MATERIAL_NAMES = {
    METAL_WEAPON_MAT = 'Metal',
    SILK_MAT         = 'Cloth',
    THREAD_PLANT_MAT = 'Cloth',
}

local function flag_materials(def)
    local mats, seen = {}, {}
    safe(function()
        for flag, on in pairs(def.flags) do
            flag = tostring(flag)
            if on and flag:match('_MAT$') then
                local m = FLAG_MATERIAL_NAMES[flag]
                    or capitalize_first((flag:gsub('_MAT$', ''):gsub('_', ' '):lower()))
                if not seen[m] then
                    seen[m] = true
                    mats[#mats + 1] = m
                end
            end
        end
    end)
    table.sort(mats)
    return mats
end

-- Piece name -> tool itemdef, via the tool id each piece stores. Don't rebuild
-- the id from the instrument id: some lack the "_" separator.
local function get_piece_tools(inst)
    local by_id, by_name = {}, {}
    for _, tool in ipairs(df.global.world.raws.itemdefs.tools) do
        local id = safe(function() return tool.id end)
        if id then by_id[id] = tool end
    end
    safe(function()
        for _, piece in ipairs(inst.pieces) do
            by_name[to_utf8(piece.name):lower()] = by_id[piece.id]
        end
    end)
    return by_name
end

local function add_raw_materials(labels, inst)
    local tools = get_piece_tools(inst)
    for i, label in ipairs(labels) do
        -- only fill pieces the description left without a material
        if not label:find('@@MAT:', 1, true) and not label:find('%(') then
            local tool = tools[label:lower()]
            local mats = tool and flag_materials(tool) or {}
            if #mats > 0 then
                labels[i] = ('%s (%s)'):format(label, format_materials_colored(mats))
            end
        end
    end
    return labels
end

local function raw_body_line(inst)
    local mats = flag_materials(inst)
    if #mats == 0 then return '' end
    return 'Body: ' .. format_materials_colored(mats)
end

local function get_single_piece_body(inst)
    local desc = get_instrument_description(inst)
    if desc == '' then return raw_body_line(inst) end
    local text = to_utf8(desc):lower():gsub('%s+', ' ')
    local mat_hits = collect_material_hits(text)

    local horn_mat = extract_horn_material(text, mat_hits)
    if horn_mat then
        return ('Body: Horn (%s)'):format(colorize_material_label(horn_mat))
    end

    local consists_mat, consists_noun = extract_consists_of_material(text, mat_hits)
    if consists_mat then
        local part = consists_noun or 'Body'
        return ('Body: %s (%s)'):format(part, colorize_material_label(consists_mat))
    end

    local pipes_mat, pipes_noun = extract_consisting_of_pipes_material(text, mat_hits)
    if pipes_mat then
        return ('Body: %s (%s)'):format(pipes_noun or 'Pipes', colorize_material_label(pipes_mat))
    end

    local mat = extract_main_body_material(text, mat_hits)
    if mat then
        return 'Body: ' .. colorize_material_label(mat)
    end
    return raw_body_line(inst)
end

local function get_pieces(inst)
    local pieces = safe(function() return inst.pieces end)
    local items = pieces and #pieces > 0 and collect_pieces(pieces) or {}
    if #items == 0 then
        return get_single_piece_body(inst)
    end
    local desc = get_instrument_description(inst)
    items = extract_piece_materials_from_desc(items, desc)
    items = add_raw_materials(items, inst)
    local lines = { 'Pieces:' }
    for _, label in ipairs(items) do lines[#lines + 1] = '- ' .. label end
    return table.concat(lines, '\n')
end

-- Instrument size (raw units).
local function get_raw_size(inst)
    local s = safe(function() return inst.size end)
    if s == nil then return '' end
    return tostring(s)
end

local function enum_list(vec, enum_type)
    if not vec then return '' end
    local out, seen = {}, {}
    for _, v in ipairs(vec) do
        local name = safe(function() return enum_type[v] end)
        if name then
            local s = tostring(name)
            if not seen[s] then
                seen[s] = true
                out[#out + 1] = s
            end
        end
    end
    return table.concat(out, ', ')
end

-- Collect all instruments from itemdefs.
local instruments = {}
for idx, inst in ipairs(df.global.world.raws.itemdefs.instruments) do
    local desc = get_instrument_description(inst)
    local inst_type = get_instrument_type(inst)
    local size, kind = get_scope(desc):match('^(%S+) (%S+)$')
    -- Cut-off descriptions lose the size sentence; the flag still tells the kind.
    if not kind then
        local built = safe(function() return inst.flags.PLACED_AS_BUILDING end)
        if built ~= nil then kind = built and 'stationary' or 'hand-held' end
    end
    instruments[idx] = {
        name = get_instrument_name(inst),
        type = inst_type,
        subtype = recognize_subtype(inst_type, desc),
        pitch = get_pitch_range(inst),
        pieces = get_pieces(inst),
        size = size or 'Unknown',
        raw_size = get_raw_size(inst),
        kind = kind or 'Unknown',
        sound = enum_list(safe(function() return inst.sound_production end),
            df.sound_production_type),
        pitch_choice = enum_list(safe(function() return inst.pitch_choice end),
            df.pitch_choice_type),
        tuning = enum_list(safe(function() return inst.tuning end),
            df.tuning_type),
        -- a description starting in lowercase has lost its opening in the game data
        desc = desc:match('^%l') and ('[Beginning truncated in game data] ... ' .. desc) or desc,
        civs = {},
    }
end

-- Size sentence lost: borrow the size of the closest-volume instrument of the
-- same kind, and label it as an estimate.
local known_sizes = {}
for _, inst in pairs(instruments) do
    local v = tonumber(inst.raw_size)
    if inst.size ~= 'Unknown' and v and v > 0 then
        known_sizes[#known_sizes + 1] = { volume = v, size = inst.size, kind = inst.kind }
    end
end
for _, inst in pairs(instruments) do
    local v = tonumber(inst.raw_size)
    if inst.size == 'Unknown' and v and v > 0 then
        local best, best_dist
        for _, k in ipairs(known_sizes) do
            local dist = math.abs(math.log(v / k.volume))
            if k.kind == inst.kind and (not best_dist or dist < best_dist) then
                best, best_dist = k, dist
            end
        end
        if best then inst.size = best.size end
    end
end

-- Civilization names and races.
local civ_names = {}
local civ_races = {} -- civ_id -> normalized race token (DWARF, ELF, ...)
local civ_instruments = {} -- civ_id -> set of instrument indices

for _, entity in ipairs(df.global.world.entities.all) do
    local civ_id = safe(function() return entity.id end)
    if civ_id then
        civ_names[civ_id] = safe(function()
            return dfhack.translation.translateName(entity.name, true)
        end) or ('Civilization #' .. tostring(civ_id))
        local race_id = safe(function() return entity.race end)
        local token = race_id and safe(function()
            return dfhack.units.getRaceNameById(race_id)
        end)
        civ_races[civ_id] = normalize_race(token)
        civ_instruments[civ_id] = {}
    end
end

-- Primary path: source_enid on the instrument definition itself.
for idx, inst in ipairs(df.global.world.raws.itemdefs.instruments) do
    local civ_id = safe(function() return inst.source_enid end)
    if civ_id and civ_id >= 0 and civ_instruments[civ_id] then
        civ_instruments[civ_id][idx] = true
    end
end

-- Fallback path: through musical forms.
for _, form in ipairs(df.global.world.musical_forms.all) do
    local civ = safe(function() return form.civ_id end)
        or safe(function() return form.entity_id end)
    if civ and civ_instruments[civ] then
        local voices = safe(function() return form.voices end)
        if voices then
            for _, v in ipairs(voices) do
                local subtype = safe(function() return v.instrument_subtype end)
                if subtype and subtype >= 0 and instruments[subtype] then
                    civ_instruments[civ][subtype] = true
                end
            end
        end
    end
end

-- Build per-instrument civilization lists.
for civ_id, set in pairs(civ_instruments) do
    for iid in pairs(set) do
        if instruments[iid] then
            instruments[iid].civs[#instruments[iid].civs + 1] = civ_id
        end
    end
end

-- Group instruments by civilization.
local civ_instrument_lists = {}
local total_instruments = 0
local total_civs_with_insts = 0

for idx, inst in pairs(instruments) do
    total_instruments = total_instruments + 1
    for _, civ_id in ipairs(inst.civs) do
        civ_instrument_lists[civ_id] = civ_instrument_lists[civ_id] or {}
        civ_instrument_lists[civ_id][#civ_instrument_lists[civ_id] + 1] = inst
    end
end

for _ in pairs(civ_instrument_lists) do
    total_civs_with_insts = total_civs_with_insts + 1
end

-- World name.
local function world_name_in(english)
    local n = safe(function()
        return dfhack.translation.translateName(df.global.world.world_data.name, english)
    end)
    if n and n ~= '' then return html(n) end
end

local native, english = world_name_in(false), world_name_in(true)
local full_name = native and english and ('%s (%s)'):format(native, english) or native or english

local title = 'Musical Instruments by Civilization'
local heading = title
if full_name then
    title = full_name .. ' - ' .. title
    heading = heading .. ' of<br>\n' .. full_name
end

local function js(s)
    s = to_utf8(s)
    s = s:gsub('\r', '\n'):gsub('◙', '\n')
    return (s:gsub('\\', '\\\\'):gsub('"', '\\"'):gsub('\n', '\\n'):gsub('\t', '\\t'))
end

local function bold_label(line)
    local label, rest = line:match('^([^:]+):(.*)$')
    local material_marker = line:find('@@MAT:', 1, true)
    if label and (not material_marker or #label < material_marker) then
        return '<b>' .. label .. '</b>:' .. rest
    end
    return line
end

-- Build per-civ tables, grouped by race.
local table_html = {}
local table_scripts = {}
local index_links = {}

local civ_ids = {}
for civ_id in pairs(civ_instrument_lists) do
    civ_ids[#civ_ids + 1] = civ_id
end

local civs_by_race = {}
for _, civ_id in ipairs(civ_ids) do
    local race = civ_races[civ_id] or 'UNKNOWN'
    civs_by_race[race] = civs_by_race[race] or {}
    civs_by_race[race][#civs_by_race[race] + 1] = civ_id
end

local races_present = {}
for civ_id, race in pairs(civ_races) do
    if RACE_COLORS[race] then
        races_present[race] = true
    end
end
for race in pairs(races_present) do
    if not civs_by_race[race] then
        civs_by_race[race] = {}
    end
end

local race_order = {}
for _, r in ipairs(RACE_ORDER) do
    if civs_by_race[r] then race_order[#race_order + 1] = r end
end

for _, race in ipairs(race_order) do
    table.sort(civs_by_race[race], function(a, b)
        return (civ_names[a] or '') < (civ_names[b] or '')
    end)
end

for _, race in ipairs(race_order) do
    local race_name = RACE_NAMES[race] or race
    local race_color = RACE_COLORS[race] or '#ffffff'

    table_html[#table_html + 1] = ('<h2 class="race" style="color:%s">%s</h2>')
        :format(race_color, html(race_name))

    if #civs_by_race[race] == 0 then
        table_html[#table_html + 1] = '<p class="empty">No instrument-bearing civilizations of this race were found in this world.</p>'
    end

    for _, civ_id in ipairs(civs_by_race[race]) do
        local list = civ_instrument_lists[civ_id] or {}
        local civ_name = civ_names[civ_id] or ('Civilization #' .. tostring(civ_id))
        local anchor = ('civ-%d'):format(civ_id)
        local tbody_id = ('tbody-civ-%d'):format(civ_id)

        index_links[#index_links + 1] = ('<a href="#%s" style="color:%s">%s <span>%d</span></a>')
            :format(anchor, race_color, html(civ_name), #list)

        table.sort(list, function(a, b)
            if a.type ~= b.type then return a.type < b.type end
            return a.name < b.name
        end)

        local rows = {}
        for _, inst in ipairs(list) do
            local translated_name = translate_instrument_name(inst.name, race)
            local display_name = inst.name
            if translated_name ~= '' and translated_name:lower() ~= inst.name:lower() then
                display_name = inst.name .. '\n@@TR:(' .. translated_name .. ')@@'
            end

            local structure_lines = {}
            structure_lines[#structure_lines + 1] = bold_label('Type: ' .. inst.type)
            if inst.pieces ~= '' then
                for line in inst.pieces:gmatch('[^\n]+') do
                    structure_lines[#structure_lines + 1] = bold_label(line)
                end
            end
            local structure = table.concat(structure_lines, '\n')

            local bulk_lines = {}
            bulk_lines[#bulk_lines + 1] = bold_label('Size: ' .. inst.size)
            if inst.raw_size ~= '' then
                bulk_lines[#bulk_lines + 1] = bold_label('Volume: ' .. inst.raw_size)
            end
            bulk_lines[#bulk_lines + 1] = bold_label('Kind: ' .. inst.kind)
            local bulk = table.concat(bulk_lines, '\n')

            local prop_lines = {}
            if inst.pitch ~= '' then prop_lines[#prop_lines + 1] = bold_label('Pitch (range): ' .. inst.pitch) end
            if inst.sound ~= '' then prop_lines[#prop_lines + 1] = bold_label('Sound Produced: ' .. inst.sound) end
            if inst.pitch_choice ~= '' then prop_lines[#prop_lines + 1] = bold_label('Pitch choice: ' .. inst.pitch_choice) end
            if inst.tuning ~= '' then prop_lines[#prop_lines + 1] = bold_label('Tuning: ' .. inst.tuning) end
            local props = table.concat(prop_lines, '\n')

            rows[#rows + 1] = ('["%s","%s","%s","%s","%s","%s"]')
                :format(js(display_name), js(inst.subtype), js(structure), js(bulk), js(props), js(inst.desc))
        end

        table_html[#table_html + 1] = ('<h3 id="%s" style="color:%s">%s <span class="count">(%d)</span></h3>')
            :format(anchor, race_color, html(civ_name), #list)
        if #list == 0 then
            table_html[#table_html + 1] = '<p class="empty">No instruments generated for this civilization.</p>'
        else
            table_html[#table_html + 1] = '<table>'
            table_html[#table_html + 1] = '<tr>'
            table_html[#table_html + 1] = ('<th class="sortable" data-col="0" data-tbody="%s">Instrument</th>'):format(tbody_id)
            table_html[#table_html + 1] = ('<th class="sortable" data-col="1" data-tbody="%s">Subtype</th>'):format(tbody_id)
            table_html[#table_html + 1] = ('<th class="sortable" data-col="2" data-tbody="%s">Structure</th>'):format(tbody_id)
            table_html[#table_html + 1] = ('<th class="sortable" data-col="3" data-tbody="%s">Bulk</th>'):format(tbody_id)
            table_html[#table_html + 1] = ('<th class="sortable" data-col="4" data-tbody="%s">Sound Properties</th>'):format(tbody_id)
            table_html[#table_html + 1] = ('<th class="sortable" data-col="5" data-tbody="%s">Description</th>'):format(tbody_id)
            table_html[#table_html + 1] = '</tr>'
            table_html[#table_html + 1] = ('<tbody id="%s"></tbody>'):format(tbody_id)
            table_html[#table_html + 1] = '</table>'

            table_scripts[#table_scripts + 1] = ('var rows_%d = [\n%s\n];')
                :format(civ_id, table.concat(rows, ',\n'))
        end
    end
end

local out = {}
out[#out + 1] = ([[<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<title>{{TITLE}}</title>
<style>
  body { background: #000; color: #fff; font-family: sans-serif; }
  table { width: 100%; border-collapse: collapse; margin-bottom: 2em; }
  a { color: #fff; }
  h1 { text-align: center; font: bold 44px Georgia, serif; letter-spacing: 3px;
       text-transform: uppercase; padding: 20px 0; margin: 20px 0 30px;
       border-top: 3px double #fff; border-bottom: 3px double #fff; }
  h2.race { font: bold 34px Georgia, serif; letter-spacing: 2px; margin: 40px 0 10px;
            border-bottom: 2px solid currentColor; padding-bottom: 6px; }
  h3 { font: bold 24px Georgia, serif; letter-spacing: 1px; margin: 24px 0 8px; }
  h3 .count { font-size: 0.6em; opacity: 0.6; }
  .description { text-align: justify; }
  .total { text-align: center; }
  .empty { font-style: italic; opacity: 0.6; margin: 0 0 1.5em 0; }
  #index { table-layout: fixed; margin-bottom: 40px; }
  #index td { padding: 0; text-align: center; }
  #index a { display: block; padding: 8px; font-size: 15px; text-decoration: none; }
  #index a span { opacity: 0.6; margin-left: 6px; }
  #index a:hover { background: #fff; color: #000; }
  th, td { border: 1px solid #fff; padding: 5px; text-align: left; vertical-align: top; }
  th { font-size: 18px; text-align: center; }
  th.sortable { cursor: pointer; user-select: none; }
  th.sortable:hover { background: #222; }
  th.sortable::after { content: " \25B4\25BE"; opacity: 0.4; font-size: 0.6em; }
  th.sortable.asc::after { content: " \25B2"; opacity: 1; }
  th.sortable.desc::after { content: " \25BC"; opacity: 1; }
  td.name { width: 8%; }
  td.name .tr { display: block; text-align: right; font-weight: normal; font-size: 0.9em; opacity: 0.85; }
  td.subtype { width: 8%; font-size: 14px; }
  td.structure { width: 10%; font-size: 14px; line-height: 1.35; }
  td.bulk { width: 8%; font-size: 14px; line-height: 1.35; text-transform: capitalize; }
  td.props { width: 22%; font-size: 14px; line-height: 1.35; }
  td.desc { width: 44%; text-align: justify; font-size: 16px; line-height: 1.4; }
  .mat-wood { color: #9c6633; }
  .mat-cloth { color: #b8a600; }
  .mat-leather { color: #cc6600; }
  .mat-stone { color: #c8c8c8; }
  .mat-bone { color: #ffff99; }
  .mat-shell { color: #ffc3a1; }
  .mat-metal { color: #6e6e6e; }
  .mat-glass { color: #33cc55; }
  .mat-ceramic { color: #33dddd; }
</style>
</head>
<body>
<h1>{{HEADING}}</h1>
<p class="description">In Dwarf Fortress, musical instruments (<b>¿</b>) are procedurally generated items created during world generation, and each civilization has its own unique instrument names (translatable from their language), designs, and components. They are divided into four categories: keyboard, stringed, wind, and percussion. They can be either hand-held or large stationary instruments. Some are crafted as single pieces, while others require multiple components (<b>¢</b>) manufactured at different workshops. Components made of <span class="mat-wood">wood</span>, <span class="mat-stone">stone</span>, <span class="mat-bone">bone</span>, <span class="mat-shell">shell</span>, <span class="mat-cloth">cloth</span>, and silk are made at the <span class="mat-wood">c</span><span class="mat-stone">r</span><span class="mat-bone">a</span><span class="mat-shell">f</span><span class="mat-cloth">t</span><span class="mat-stone">s</span><span class="mat-silk">d</span><span class="mat-wood">w</span><span class="mat-stone">a</span><span class="mat-bone">r</span><span class="mat-shell">f</span>'s workshop (only small parts of <span class="mat-stone">stone</span> are made here). Large components made of <span class="mat-stone">stone</span> are made at the <span class="mat-stone">stoneworker</span>'s workshop. <span class="mat-leather">Leather</span> parts are all made at the <span class="mat-leather">leather</span> works. Components made of <span class="mat-metal">metal</span>, <span class="mat-glass">glass</span> or <span class="mat-ceramic">ceramic</span> are made in their respective forge/furnace (<span class="mat-metal">metalsmith's</span>, <span class="mat-glass">glass</span>, <span class="mat-ceramic">kiln</span>). Fully assembled instruments have a high base value, and their overall quality, description, and required assembly skill are determined by their main component. Because instruments are randomly generated, they can range from recognizable real-world designs, such as organs, to bizarre and seemingly impractical creations unique to the dwarven world (such as a musical triangle made of bone). Creatures will only play instruments required by songs or dances they know, meaning simply having an instrument available does not guarantee its use.</p>
<div class="description">Instruments can be further divided into (non-canonical) subcategories:
<ul>
<li><b>Keyboards:</b> organ (<a href="https://en.wikipedia.org/wiki/Pipe_organ" target="_blank" rel="noopener noreferrer">pipe organ</a>), bell (<a href="https://en.wikipedia.org/wiki/Carillon" target="_blank" rel="noopener noreferrer">carillon</a>), string (<a href="https://en.wikipedia.org/wiki/Piano" target="_blank" rel="noopener noreferrer">piano</a>), and reed (<a href="https://en.wikipedia.org/wiki/Reed_organ" target="_blank" rel="noopener noreferrer">harmonium</a>)</li>
<li><b>Stringed:</b> necked (<a href="https://en.wikipedia.org/wiki/Guitar" target="_blank" rel="noopener noreferrer">guitar</a>), yoked (<a href="https://en.wikipedia.org/wiki/Lyre" target="_blank" rel="noopener noreferrer">lyre</a>), framed (<a href="https://en.wikipedia.org/wiki/Harp" target="_blank" rel="noopener noreferrer">harp</a>), and body stringed (<a href="https://en.wikipedia.org/wiki/Zither" target="_blank" rel="noopener noreferrer">zither</a>)</li>
<li><b>Wind:</b> individual tube (<a href="https://en.wikipedia.org/wiki/Flute" target="_blank" rel="noopener noreferrer">flute</a>), multiple pipes (<a href="https://en.wikipedia.org/wiki/Pan_flute" target="_blank" rel="noopener noreferrer">pan flute</a>), horn (<a href="https://en.wikipedia.org/wiki/Trumpet" target="_blank" rel="noopener noreferrer">trumpet</a>), free reed (<a href="https://en.wikipedia.org/wiki/Harmonica" target="_blank" rel="noopener noreferrer">harmonica</a>), and bagpipe (<a href="https://en.wikipedia.org/wiki/Great_Highland_bagpipe" target="_blank" rel="noopener noreferrer">great Highland bagpipe</a>).</li>
<li><b>Percussion:</b> drum (<a href="https://en.wikipedia.org/wiki/Hourglass_drum" target="_blank" rel="noopener noreferrer">hourglass drum</a>), block (<a href="https://en.wikipedia.org/wiki/Woodblock_(instrument)" target="_blank" rel="noopener noreferrer">woodblock</a>), bar (<a href="https://en.wikipedia.org/wiki/Xylophone" target="_blank" rel="noopener noreferrer">xylophone</a>), chime (<a href="https://en.wikipedia.org/wiki/Mark_tree" target="_blank" rel="noopener noreferrer">mark tree</a>), triangle (<a href="https://en.wikipedia.org/wiki/Triangle_(musical_instrument)" target="_blank" rel="noopener noreferrer">musical triangle</a>), bell (<a href="https://en.wikipedia.org/wiki/Handbell" target="_blank" rel="noopener noreferrer">handbell</a>), ring (<a href="https://en.wikipedia.org/wiki/Tambourine" target="_blank" rel="noopener noreferrer">tambourine</a>), and bowl (<a href="https://en.wikipedia.org/wiki/Singing_bowl" target="_blank" rel="noopener noreferrer">singing bowl</a>)</li>
</ul>
</div>]]):gsub('{{(%u+)}}', function(k)
    local map = { TITLE = title, HEADING = heading }
    return (map[k] or ''):gsub('%%', '%%%%')
end)

out[#out + 1] = ('<p class="total">Total instruments found: %d across %d civilizations</p>')
    :format(total_instruments, total_civs_with_insts)

if #index_links > 0 then
    local INDEX_COLUMNS = 7
    local INDEX_ROWS = math.max(1, math.ceil(#index_links / INDEX_COLUMNS))
    out[#out + 1] = '<table id="index">'
    for r = 0, INDEX_ROWS - 1 do
        local cells = {}
        for c = 1, INDEX_COLUMNS do
            cells[c] = ('<td>%s</td>'):format(index_links[r * INDEX_COLUMNS + c] or '')
        end
        out[#out + 1] = '<tr>' .. table.concat(cells) .. '</tr>'
    end
    out[#out + 1] = '</table>'
end

for _, block in ipairs(table_html) do
    out[#out + 1] = block
end

out[#out + 1] = '<script>\n'
for _, s in ipairs(table_scripts) do
    out[#out + 1] = s
end
out[#out + 1] = [[
function escapeHtml(s) {
    var parts = String(s).split(/(<\/?b>)/);
    for (var i = 0; i < parts.length; i++) {
        if (parts[i] === '<b>' || parts[i] === '</b>') continue;
        parts[i] = parts[i]
            .replace(/&/g, '&amp;')
            .replace(/</g, '&lt;')
            .replace(/>/g, '&gt;');
    }
	return parts.join('')
        .replace(/@@MAT:(#[0-9a-fA-F]{6}):([^@]+)@@/g, '<span style="color:$1">$2</span>')
        .replace(/\n@@TR:([^@]+)@@/g, '<span class="tr">$1</span>')
        .replace(/\n/g, '<br>');
}
function renderTable(civId, col, asc) {
    var rows = window['rows_' + civId];
    var tbody = document.getElementById('tbody-civ-' + civId);
    if (!rows || !tbody) return;
    var data = rows.slice();
    if (col >= 0) {
        data.sort(function(a, b) {
            var x = a[col].toLowerCase(), y = b[col].toLowerCase();
            if (x < y) return asc ? -1 : 1;
            if (x > y) return asc ? 1 : -1;
            return 0;
        });
    }
    var html = '';
    for (var i = 0; i < data.length; i++) {
        var r = data[i];
        html += '<tr><td class="name"><b>' + escapeHtml(r[0]) + '</b></td>'
              + '<td class="subtype">' + escapeHtml(r[1]) + '</td>'
              + '<td class="structure">' + escapeHtml(r[2]) + '</td>'
              + '<td class="bulk">' + escapeHtml(r[3]) + '</td>'
              + '<td class="props">' + escapeHtml(r[4]) + '</td>'
              + '<td class="desc">' + escapeHtml(r[5]) + '</td></tr>';
    }
    tbody.innerHTML = html;
}
var sortState = {};
document.querySelectorAll('th.sortable').forEach(function(th) {
    th.addEventListener('click', function() {
        var tbodyId = th.getAttribute('data-tbody');
        var civId = parseInt(tbodyId.replace('tbody-civ-', ''), 10);
        var col = parseInt(th.getAttribute('data-col'), 10);
        var st = sortState[tbodyId] || {col: -1, asc: true};
        if (st.col === col) { st.asc = !st.asc; }
        else { st.col = col; st.asc = true; }
        sortState[tbodyId] = st;
        document.querySelectorAll('th[data-tbody="' + tbodyId + '"]').forEach(function(h) {
            h.classList.remove('asc', 'desc');
        });
        th.classList.add(st.asc ? 'asc' : 'desc');
        renderTable(civId, st.col, st.asc);
    });
});
Object.keys(window).forEach(function(k) {
    if (k.indexOf('rows_') === 0) {
        var civId = parseInt(k.replace('rows_', ''), 10);
        renderTable(civId, -1, true);
    }
});
]]
out[#out + 1] = '</script>'
out[#out + 1] = '</body>\n</html>'

local world_name = safe(dfhack.world.ReadWorldFolder)
    or safe(function()
        return dfhack.translation.translateName(df.global.world.world_data.name, true)
    end)
    or 'world'
world_name = tostring(world_name):gsub('[^%w_%-]', '_')
local path = ('%s/pro_ins_gat_%s.html'):format(dfhack.getDFPath(), world_name)

local f = assert(io.open(path, 'w'))
f:write(table.concat(out, '\n'), '\n')
f:close()

print(('Musical instruments: %d across %d civilizations, wrote report to %s')
    :format(total_instruments, total_civs_with_insts, path))
