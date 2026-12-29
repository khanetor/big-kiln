//! The choices, people, finds, weather and maps that make one game differ from the next.

/// A lasting decision. Every one helps with something and costs something.
pub const Rule = enum {
    lamp_shifts,
    early_nights,
    thin_soup,
    second_helpings,
    sickbed_soup,
    light_duty,
    big_fires,
    banked_embers,
    long_days,
    evening_songs,
    heavy_loads,
    light_feet,

    pub fn name(r: Rule) [:0]const u8 {
        return switch (r) {
            .lamp_shifts => "Lamp shifts",
            .early_nights => "Early nights",
            .thin_soup => "Thin soup",
            .second_helpings => "Second helpings",
            .sickbed_soup => "Sickbed soup",
            .light_duty => "Light duty",
            .big_fires => "Big fires",
            .banked_embers => "Banked embers",
            .long_days => "Long days",
            .evening_songs => "Evening songs",
            .heavy_loads => "Heavy loads",
            .light_feet => "Light feet",
        };
    }

    pub fn boon(r: Rule) [:0]const u8 {
        return switch (r) {
            .lamp_shifts => "Folk work outside the light at night",
            .early_nights => "Folk work a quarter faster by day",
            .thin_soup => "Each root makes 3 bowls, not 2",
            .second_helpings => "Fed folk work a quarter faster",
            .sickbed_soup => "The ill recover twice as fast",
            .light_duty => "The ill keep working at half speed",
            .big_fires => "The light reaches a fifth further",
            .banked_embers => "The kiln burns a fifth less",
            .long_days => "Folk work a fifth faster",
            .evening_songs => "Spirit rises every nightfall",
            .heavy_loads => "Folk carry 5 at a time, not 3",
            .light_feet => "Folk walk a third faster",
        };
    }

    pub fn price(r: Rule) [:0]const u8 {
        return switch (r) {
            .lamp_shifts => "The cold makes them ill much sooner",
            .early_nights => "Nobody gathers or crafts at night",
            .thin_soup => "Spirit drops at every supper",
            .second_helpings => "Everyone eats 2 bowls a night",
            .sickbed_soup => "The ill eat 2 bowls a night",
            .light_duty => "They take twice as long to recover",
            .big_fires => "The kiln burns a quarter more",
            .banked_embers => "The light shrinks by an eighth",
            .long_days => "Spirit wears away faster",
            .evening_songs => "Folk work a tenth slower",
            .heavy_loads => "They walk a sixth slower",
            .light_feet => "They carry 2 at a time, not 3",
        };
    }
};

pub const Dilemma = struct { ask: [:0]const u8, options: [2]Rule };

pub const dilemmas = [_]Dilemma{
    .{ .ask = "The nights are long. How do we spend them?", .options = .{ .lamp_shifts, .early_nights } },
    .{ .ask = "The cook asks how to fill the kettle.", .options = .{ .thin_soup, .second_helpings } },
    .{ .ask = "Some of us are ill. What do we ask of them?", .options = .{ .sickbed_soup, .light_duty } },
    .{ .ask = "How hot should the kiln run?", .options = .{ .big_fires, .banked_embers } },
    .{ .ask = "People are tired. What do they need more of?", .options = .{ .long_days, .evening_songs } },
    .{ .ask = "The paths are icy. How should we haul?", .options = .{ .heavy_loads, .light_feet } },
};

pub const Skill = enum {
    cook,
    woodcutter,
    miner,
    forager,
    carpenter,
    healer,
    runner,
    singer,

    pub fn name(s: Skill) [:0]const u8 {
        return switch (s) {
            .cook => "Cook",
            .woodcutter => "Woodcutter",
            .miner => "Miner",
            .forager => "Forager",
            .carpenter => "Carpenter",
            .healer => "Healer",
            .runner => "Runner",
            .singer => "Singer",
        };
    }

    pub fn gift(s: Skill) [:0]const u8 {
        return switch (s) {
            .cook => "cooks twice as fast",
            .woodcutter => "fells trees fast and carries more logs",
            .miner => "breaks rock fast and carries more",
            .forager => "digs roots fast and carries more",
            .carpenter => "saws fast and mends what breaks",
            .healer => "helps the ill recover sooner",
            .runner => "walks half as fast again",
            .singer => "lifts spirit every nightfall",
        };
    }
};

pub const names = [_][:0]const u8{ "Tansy", "Bram", "Wren", "Osk", "Pim", "Sorrel", "Fenn", "Tilda", "Marl", "Juniper", "Hob", "Odda" };

/// Something rare buried far out in the cold. Each works for the rest of the game.
pub const Relic = enum {
    brass_boots,
    great_bellows,
    seed_pouch,
    old_sled,
    storm_glass,
    music_box,

    pub fn name(r: Relic) [:0]const u8 {
        return switch (r) {
            .brass_boots => "Brass boots",
            .great_bellows => "Great bellows",
            .seed_pouch => "Seed pouch",
            .old_sled => "Old sled",
            .storm_glass => "Storm glass",
            .music_box => "Music box",
        };
    }

    pub fn gift(r: Relic) [:0]const u8 {
        return switch (r) {
            .brass_boots => "You walk faster",
            .great_bellows => "The kiln burns less",
            .seed_pouch => "Roots grow back twice as fast",
            .old_sled => "You carry 8 more",
            .storm_glass => "Blizzards are seen sooner and break less",
            .music_box => "Spirit wears away slower",
        };
    }
};

pub const Storm = enum {
    gale,
    freeze,
    snowfall,
    last,

    pub const Traits = struct {
        /// Extra fuel burnt, light lost and warmth drained.
        cold: f32,
        /// Seconds between things breaking.
        breaks: f32,
        /// Walking speed at its height.
        pace: f32,
    };

    pub fn traits(s: Storm) Traits {
        return switch (s) {
            .gale => .{ .cold = 0.7, .breaks = 6, .pace = 1 },
            .freeze => .{ .cold = 1.7, .breaks = 30, .pace = 1 },
            .snowfall => .{ .cold = 0.8, .breaks = 14, .pace = 0.6 },
            .last => .{ .cold = 1.1, .breaks = 5, .pace = 0.85 },
        };
    }

    pub fn name(s: Storm) [:0]const u8 {
        return switch (s) {
            .gale => "Howling gale",
            .freeze => "Deep freeze",
            .snowfall => "Heavy snowfall",
            .last => "The last blizzard",
        };
    }

    pub fn advice(s: Storm) [:0]const u8 {
        return switch (s) {
            .gale => "It tears things apart. Be ready to mend",
            .freeze => "The kiln will devour logs. Fill it",
            .snowfall => "Everyone will wade slowly. Haul now",
            .last => "Everything at once. Outlast it to win",
        };
    }
};

pub const Valley = enum {
    pinehollow,
    greyscar,
    rootmere,
    coldwell,

    pub const Profile = struct {
        name: [:0]const u8,
        blurb: [:0]const u8,
        /// The three always add up to the same number of nodes.
        trees: usize,
        rocks: usize,
        roots: usize,
        /// Chance weights of a gale, a freeze and a snowfall.
        weather: [3]f32,
        /// Turns everything far from camp, so each valley has its own way out.
        turn: f32,
        /// Meadow colour once the snow melts.
        grass: [3]f32,
    };

    pub fn profile(v: Valley) Profile {
        return switch (v) {
            .pinehollow => .{ .name = "Pinehollow", .blurb = "A gentle valley with a bit of everything", .trees = 125, .rocks = 30, .roots = 24, .weather = .{ 1, 1, 1 }, .turn = 0, .grass = .{ 0.48, 0.76, 0.26 } },
            .greyscar => .{ .name = "Greyscar", .blurb = "Rock everywhere, few trees, and wrecking gales", .trees = 90, .rocks = 64, .roots = 25, .weather = .{ 4, 1, 1 }, .turn = 2.2, .grass = .{ 0.60, 0.72, 0.30 } },
            .rootmere => .{ .name = "Rootmere", .blurb = "Plenty to eat, little stone, and deep snow", .trees = 104, .rocks = 20, .roots = 55, .weather = .{ 1, 1, 4 }, .turn = 4.1, .grass = .{ 0.34, 0.74, 0.40 } },
            .coldwell => .{ .name = "Coldwell", .blurb = "Thick forest, thin food, and bitter freezes", .trees = 136, .rocks = 27, .roots = 16, .weather = .{ 1, 4, 1 }, .turn = 5.3, .grass = .{ 0.40, 0.68, 0.46 } },
        };
    }
};
