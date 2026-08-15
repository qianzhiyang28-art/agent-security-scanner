local Config = {}

Config.TITLE = "Nightgate Defense"
Config.WALL_X_RATIO = 0.145
Config.MAX_ENEMIES = 64
Config.MAX_PROJECTILES = 140
Config.MAX_PARTICLES = 180
Config.MAX_FLOATING_TEXT = 40

Config.COLORS = {
    background = { 15, 15, 35, 255 },
    surface = { 27, 27, 58, 255 },
    primary = { 33, 189, 174, 255 },
    purple = { 108, 92, 231, 255 },
    danger = { 255, 71, 87, 255 },
    gold = { 255, 198, 73, 255 },
    frost = { 83, 211, 255, 255 },
    holy = { 255, 225, 126, 255 },
    text = { 244, 239, 222, 255 },
}

Config.HEROES = {
    {
        id = "ranger",
        name = "精灵神射手",
        sprite = "image/nightgate/heroes/elfsharpshooter.png",
        yOffset = -22,
        cooldown = 0.78,
        damage = 9,
        color = { 76, 232, 170, 255 },
    },
    {
        id = "knight",
        name = "埃尔里克",
        sprite = "image/nightgate/heroes/aelrik.png",
        yOffset = -70,
        cooldown = 1.05,
        damage = 14,
        color = { 255, 198, 73, 255 },
    },
    {
        id = "frost",
        name = "寒霜术士",
        sprite = "image/nightgate/heroes/capablecryomancer.png",
        yOffset = -118,
        cooldown = 1.24,
        damage = 18,
        color = { 83, 211, 255, 255 },
    },
    {
        id = "priest",
        name = "受膏祭司",
        sprite = "image/nightgate/heroes/anointedhighpriest.png",
        yOffset = -166,
        cooldown = 1.48,
        damage = 22,
        color = { 255, 225, 126, 255 },
    },
}

Config.ENEMIES = {
    {
        id = "bones",
        sprite = "image/nightgate/monsters/decrepitbones.png",
        hp = 30,
        speed = 26,
        attack = 7,
        reward = 5,
        size = 38,
        tint = { 224, 224, 214, 255 },
    },
    {
        id = "rat",
        sprite = "image/nightgate/monsters/giantrat.png",
        hp = 23,
        speed = 38,
        attack = 5,
        reward = 4,
        size = 34,
        tint = { 210, 176, 145, 255 },
    },
    {
        id = "orc",
        sprite = "image/nightgate/monsters/orcreaver.png",
        hp = 58,
        speed = 21,
        attack = 11,
        reward = 8,
        size = 46,
        tint = { 120, 224, 135, 255 },
    },
    {
        id = "wisp",
        sprite = "image/nightgate/monsters/glowingwisp.png",
        hp = 40,
        speed = 34,
        attack = 9,
        reward = 7,
        size = 40,
        tint = { 95, 198, 255, 255 },
    },
    {
        id = "eye",
        sprite = "image/nightgate/monsters/ghastlyeye.png",
        hp = 76,
        speed = 20,
        attack = 14,
        reward = 11,
        size = 50,
        tint = { 220, 97, 193, 255 },
    },
    {
        id = "golem",
        sprite = "image/nightgate/monsters/armoredgoliath.png",
        hp = 130,
        speed = 14,
        attack = 20,
        reward = 18,
        size = 58,
        tint = { 235, 124, 86, 255 },
    },
}

Config.SPELLS = {
    volley = { name = "箭雨", cooldown = 5.0 },
    frost = { name = "霜爆", cooldown = 10.0 },
    ward = { name = "圣盾", cooldown = 14.0 },
}

return Config
