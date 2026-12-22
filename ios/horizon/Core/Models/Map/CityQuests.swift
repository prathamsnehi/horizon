extension MapQuest {
    static let singapore: [MapQuest] = [
        .init(.merlion, .bay, "A Lion at Sea", "Merlion Park",
              "Find the stream of water arcing from the lion’s mouth into the bay.", 1.28683, 103.85453),
        .init(.gallery, .civic, "Two Roofs, One Gallery", "National Gallery Singapore",
              "Stand on the Padang side and trace the canopy linking two old civic buildings.", 1.29049, 103.85186),
        .init(.civilisations, .civic, "River Stories", "Asian Civilisations Museum",
              "Look for the museum’s arches facing the Singapore River.", 1.28750, 103.85139),
        .init(.cavenagh, .civic, "Suspended in Time", "Cavenagh Bridge",
              "Find the old sign that still forbids cattle from crossing.", 1.28656, 103.85235),
        .init(.victoria, .civic, "Keeping Time", "Victoria Theatre",
              "Look up between the two wings to find the clock tower.", 1.28825, 103.85164),
        .init(.anderson, .civic, "Steel Lace", "Anderson Bridge",
              "Follow the curved steel lattice above the river crossing.", 1.28718, 103.85294)
    ]

    static let lisbon: [MapQuest] = [
        .init(.rossio, .baixa, "Waves in Stone", "Rossio Square",
              "Stand between the fountains and follow the waves in the black and white paving.", 38.71389, -9.13944),
        .init(.figueira, .baixa, "The Bronze Rider", "Praça da Figueira",
              "Find the mounted king in the open square east of Rossio.", 38.71340, -9.13755),
        .init(.carmo, .chiado, "Open to the Sky", "Carmo Convent",
              "Climb to the square beside the ruins and look for the roofless arches.", 38.71222, -9.14000),
        .init(.station, .baixa, "Twin Horseshoes", "Rossio Station",
              "Find the pair of horseshoe-shaped entrances below the station clock.", 38.71472, -9.14222),
        .init(.arch, .baixa, "Gateway to the River", "Rua Augusta Arch",
              "Walk toward the Tagus until a triumphal arch frames the water.", 38.70840, -9.13680),
        .init(.comercio, .baixa, "The Yellow Square", "Praça do Comércio",
              "Count the sides of the square lined with yellow arcades.", 38.70778, -9.13674)
    ]

    static let kyoto: [MapQuest] = [
        .init(.pagoda, .higashiyama, "Five Rooflines", "Yasaka Pagoda",
              "Find the five tiers of the pagoda above the tiled roofs.", 34.99855, 135.77925),
        .init(.kodai, .higashiyama, "The Temple Steps", "Kōdai-ji",
              "Follow the stone approach uphill to the temple gate.", 35.00076, 135.78111),
        .init(.sannen, .higashiyama, "Three-Year Hill", "Sannenzaka",
              "Find the bend where wooden shopfronts follow the steep stone steps.", 34.99666, 135.78101),
        .init(.yasaka, .higashiyama, "Vermilion Gate", "Yasaka Shrine",
              "Look for the bright gate at the eastern end of Shijō Street.", 35.00361, 135.77861),
        .init(.ninen, .higashiyama, "Under the Eaves", "Ninenzaka",
              "Spot a hanging lantern along the gently sloping lane.", 34.99813, 135.78072),
        .init(.kiyomizu, .higashiyama, "Above the Trees", "Kiyomizu-dera",
              "Follow the hillside path to the temple with a wooden stage above the valley.", 34.99500, 135.78500)
    ]

    static let capeTown: [MapQuest] = [
        .init(.garden, .gardens, "A Green Corridor", "Company’s Garden",
              "Find the tree-lined walk through the heart of the city.", -33.92778, 18.41694),
        .init(.museum, .gardens, "Deep Time", "Iziko South African Museum",
              "Follow the west side of the gardens toward the museum and planetarium.", -33.92889, 18.41500),
        .init(.cathedral, .cityBowl, "Stone and Glass", "St George’s Cathedral",
              "Find the stone cathedral near the northern entrance to the gardens.", -33.92484, 18.41716),
        .init(.greenmarket, .cityBowl, "Cobblestone Canvas", "Greenmarket Square",
              "Look for the cobbled market square beside the Old Town House.", -33.92222, 18.42000),
        .init(.nationalGallery, .gardens, "The Garden Gallery", "South African National Gallery",
              "Spot the white gallery façade across the lawn.", -33.92898, 18.41717),
        .init(.cityHall, .cityBowl, "A Balcony over the Parade", "Cape Town City Hall",
              "Find the clock tower overlooking the Grand Parade.", -33.92528, 18.42389)
    ]

    static let sydney: [MapQuest] = [
        .init(.customs, .quay, "Port of Entry", "Customs House",
              "Look for the sandstone façade across the square from the ferry wharves.", -33.86220, 151.21089),
        .init(.cadmans, .rocks, "The Water’s Old Edge", "Cadmans Cottage",
              "Find the little sandstone cottage tucked behind the waterfront.", -33.85890, 151.20920),
        .init(.contemporary, .rocks, "Harbour Geometry", "Museum of Contemporary Art",
              "Spot the angular black and white addition overlooking the quay.", -33.85998, 151.20903),
        .init(.government, .quay, "A Buried Foundation", "Museum of Sydney",
              "Look for the outline of the first Government House in the forecourt.", -33.86350, 151.21150),
        .init(.opera, .quay, "White Sails", "Sydney Opera House",
              "Follow the eastern promenade until you can see the shells up close.", -33.85681, 151.21514),
        .init(.cenotaph, .martin, "Standing Watch", "Sydney Cenotaph",
              "Find the sailor and soldier facing away from the stone memorial.", -33.86752, 151.20748)
    ]
}
