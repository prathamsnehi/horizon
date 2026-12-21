import CoreGraphics
import CoreLocation

extension MapQuest {
    // Shared intersections keep the simulated walks on the downtown street
    // grid. Two destinations on the same branch share the walk up to the fork.
    static let catalog: [MapQuest] = {
        func corner(_ lat: Double, _ lon: Double) -> CGPoint {
            MapAtlas.local(.init(latitude: lat, longitude: lon))
        }
        let randolph = corner(41.88415, -87.62788)
        let lake = corner(41.88578, -87.62794)
        let wacker = corner(41.88681, -87.62795)
        let river = [randolph, lake, wacker]
        let north = river + [corner(41.88806, -87.62800)]
        let kinzie = north + [corner(41.88920, -87.62804)]
        let michigan = corner(41.88316, -87.62443)
        let madison = corner(41.88195, -87.62441)
        let monroe = corner(41.88065, -87.62436)
        let park = [michigan, madison, monroe]
        let balbo = park + [corner(41.87310, -87.62415)]
        let adams = corner(41.87947, -87.62773)
        let lasalle = corner(41.87958, -87.63220)
        let clark = corner(41.88328, -87.63095)
        return [
            .init(.theatre, .loop, "In the Marquee Light", "Chicago Theatre",
                  "Look up for seven red letters stacked above State Street.",
                  41.88528, -87.62778, via: [randolph]),
            .init(.daley, .loop, "The Steel Giant", "Daley Plaza",
                  "Find Picasso’s steel sculpture on the plaza west of Dearborn.",
                  41.88393, -87.63020, via: [corner(41.88326, -87.62971)]),
            .init(.cultural, .loop, "Under the Dome", "Chicago Cultural Center",
                  "Follow Washington toward the lake to the home of a Tiffany glass dome.",
                  41.88335, -87.62515, via: []),
            .init(.goodman, .loop, "Second Act", "Goodman Theatre",
                  "Turn onto Dearborn and look for the glass-fronted theatre.",
                  41.88475, -87.62994, via: [randolph, corner(41.88418, -87.62974)], after: .theatre),

            .init(.bean, .millennium, "Bent Skyline", "Cloud Gate",
                  "Walk into the plaza and find the skyline reflected in silver.",
                  41.88266, -87.62331, via: [michigan, corner(41.88310, -87.62334)], radius: 114),
            .init(.crown, .millennium, "Faces of the City", "Crown Fountain",
                  "Find two glass towers facing each other across the shallow pool.",
                  41.88173, -87.62383, via: [michigan, madison]),
            .init(.pavilion, .millennium, "Silver Ribbons", "Jay Pritzker Pavilion",
                  "Head east toward the curling steel canopy above the stage.",
                  41.88309, -87.62177, via: [michigan, corner(41.88310, -87.62334)], after: .bean),
            .init(.lurie, .millennium, "Hidden Prairie", "Lurie Garden",
                  "Follow the boardwalk between the garden beds south of the lawn.",
                  41.88153, -87.62151, via: [michigan, madison, corner(41.88194, -87.62201)], after: .crown),

            .init(.stateBridge, .river, "Over the Water", "State Street Bridge",
                  "Follow State north until the pavement gives way to the river crossing.",
                  41.88750, -87.62799, via: river, radius: 112),
            .init(.memorial, .river, "Still Water", "Vietnam Veterans Memorial",
                  "Look for the stepped plaza between State and Wabash on the south bank.",
                  41.88710, -87.62658, via: river + [corner(41.88705, -87.62794)], after: .stateBridge),
            .init(.duSable, .river, "Four Bridgehouses", "DuSable Bridge",
                  "Find the carved bridgehouses where Michigan Avenue crosses the river.",
                  41.88813, -87.62435, via: [michigan, corner(41.88736, -87.62450)], after: .cultural),
            .init(.wrigley, .river, "Clock Above the River", "Wrigley Building",
                  "Cross to the north bank and look for the white clock tower.",
                  41.88886, -87.62465, via: [michigan, corner(41.88736, -87.62450),
                                            corner(41.88880, -87.62429)], after: .duSable),

            .init(.sullivan, .architecture, "Iron Lace", "Sullivan Center",
                  "Find the intricate green metalwork curving around State and Madison.",
                  41.88189, -87.62769, via: [], radius: 123),
            .init(.federal, .architecture, "A Flash of Red", "Federal Plaza",
                  "Find the red legs of Calder’s Flamingo just off Dearborn.",
                  41.87899, -87.62979, via: [adams, corner(41.87952, -87.62943)], after: .sullivan),
            .init(.rookery, .architecture, "The Light Court", "The Rookery",
                  "Follow Adams west to the ornate entrance on LaSalle.",
                  41.87913, -87.63209, via: [adams, lasalle], after: .daley),
            .init(.willis, .architecture, "Above the Grid", "Willis Tower",
                  "Follow Adams to Wacker and look for twin antennas above the Loop.",
                  41.87898, -87.63589, via: [adams, lasalle, corner(41.87965, -87.63606)],
                  after: .rookery, radius: 148),

            .init(.lions, .grant, "Bronze Guardians", "Art Institute of Chicago",
                  "Meet the pair of lions watching over the Michigan Avenue steps.",
                  41.87958, -87.62399, via: park + [corner(41.87953, -87.62432)]),
            .init(.southGarden, .grant, "A Quiet Courtyard", "South Garden",
                  "Look for a shaded fountain just south of the museum steps.",
                  41.87847, -87.62358, via: park + [corner(41.87852, -87.62430)], after: .lions),
            .init(.fountain, .grant, "Lakefront Spray", "Buckingham Fountain",
                  "Head east through Grant Park to the great circular fountain.",
                  41.87579, -87.61894, via: park + [corner(41.87628, -87.62425),
                        corner(41.87626, -87.62102), corner(41.87581, -87.62096)],
                  after: .southGarden, radius: 158),
            .init(.agora, .grant, "A Crowd of Iron", "Agora",
                  "Find the field of towering iron figures near Roosevelt Road.",
                  41.86996, -87.62355, via: balbo + [corner(41.87001, -87.62408)],
                  after: .fountain, radius: 132),

            .init(.marina, .north, "Twin Spirals", "Marina City",
                  "Look up at the two round towers just across the river.",
                  41.88812, -87.62886, via: north, after: .stateBridge),
            .init(.blues, .north, "Backstage Pass", "House of Blues",
                  "Follow the passage off Dearborn to the music hall entrance.",
                  41.88834, -87.62957, via: kinzie + [corner(41.88922, -87.62989)], after: .marina),
            .init(.murdoch, .north, "Warehouse Clock", "Reid Murdoch Building",
                  "Follow the north bank west of Clark to the brick clock tower.",
                  41.88850, -87.63243, via: [clark, corner(41.88840, -87.63110)], after: .blues),
            .init(.mart, .north, "A Block of Stone", "Merchandise Mart",
                  "Walk west along the river to the long limestone facade.",
                  41.88842, -87.63540, via: [clark, corner(41.88840, -87.63110),
                                             corner(41.88845, -87.63304)], after: .murdoch, radius: 146)
        ]
    }()
}
