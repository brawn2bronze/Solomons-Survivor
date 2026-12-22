from ._common import option as E

OPTIONS = [
    # Rootquake (behavior 'rootquake')  A = Bramble Lance, B = Overgrowth
    E('rootquake', 'a', 1, 'impaler', 'Impaler', 'The tip bursts up under the farthest enemy it hit, dealing 80% more damage and pinning it for 1.5s.', 'Giant thorn piercing upward', pin=1.5, mult=0.8),
    E('rootquake', 'a', 1, 'heartwood', 'Heartwood', 'The roots pull back to your staff and hit everything a second time.', 'Root coiling back into a wooden heart', pause=0.22, mult=0.7),
    E('rootquake', 'a', 2, 'ancient_oak', 'Ancient Oak', 'Every 5th slam grows an oak for 7s. Enemies and shots cannot pass it.', 'Gnarled oak with a face', every=5, life=7.0, max_oaks=2, block=34.0, burst=72.0, mult=1.6),
    E('rootquake', 'a', 2, 'splinterstorm', 'Splinterstorm', 'Slams leave thorns behind. They explode when a later slam runs past them.', 'Thorn exploding into splinters', stubs=4, max_stubs=20, life=7.0, trip=46.0, radius=50.0, mult=0.6),
    E('rootquake', 'b', 1, 'thicket', 'Thicket', 'Thorns fill the gaps between the lines for 3.5s, slowing and cutting.', 'Tangled bramble bush', life=3.5, max_hedges=2, slow=0.5, mult=0.16),
    E('rootquake', 'b', 1, 'amber_tomb', 'Amber Tomb', 'Enemies killed by roots turn to amber: they block the way, then shatter.', 'Goblin frozen inside amber', life=2.4, max_statues=10, radius=54.0, mult=0.6),
    E('rootquake', 'b', 2, 'world_root', 'World Root', 'Every 6th slam tears out in 8 directions, 25% longer.', 'Tree seen from above with eight roots', every=6, lines=8, length_mult=1.25),
    E('rootquake', 'b', 2, 'strangler_fig', 'Strangler Fig', 'Everything one slam catches is dragged together into a knot.', 'Vines knotted around a skull', time=0.6, pull=95.0),
    # Wild Shape (behavior 'wild_shape')  A = The Hunt, B = Old Bear
    E('wild_shape', 'a', 1, 'alpha', 'Alpha', 'Wolf bites mark prey for 6s. Your roots hit marked enemies 50% harder.', 'Wolf head with a glowing paw mark', time=6.0, taken=1.5),
    E('wild_shape', 'a', 1, 'stag_charge', 'Stag Charge', 'After running for 2s a spirit stag charges ahead, tossing enemies aside.', 'Charging stag with a light trail', run=2.0, distance=340.0, width=28.0, mult=2.5, cooldown=3.0),
    E('wild_shape', 'a', 2, 'full_moon', 'Full Moon', 'Every 30s all three spirits walk with you at once for 6s.', 'Full moon with three animal heads', every=30.0, life=6.0),
    E('wild_shape', 'a', 2, 'hunting_party', 'Hunting Party', 'Changing spirit sends two wolves after elites, or the toughest enemy around, for 6s.', 'Two running wolves', wolves=2, max_wolves=6, life=6.0, every=0.6, mult=0.7, cooldown=4.0),
    E('wild_shape', 'b', 1, 'hibernate', 'Hibernate', 'Standing as the Bear heals 2% a second and blocks one hit every 8s.', 'Bear asleep under snow', regen=0.02, ward_cd=8.0),
    E('wild_shape', 'b', 1, 'bear_swat', 'Bear Swat', 'The Bear swats away anything that gets close.', 'Bear paw with claw marks', range=34.0, reach=72.0, every=0.8, mult=1.8),
    E('wild_shape', 'b', 2, 'grove_guardian', 'Grove Guardian', 'When you walk away the Bear stays behind for 5s, drawing enemies to it and swatting them.', 'Mossy bear standing guard', min_time=0.4, life=5.0, max_guards=2, lure=190.0, every=1.0, mult=1.2),
    E('wild_shape', 'b', 2, 'antler_crown', 'Antler Crown', 'Changing spirit bursts a crown of antlers around you, clearing shots and shoving enemies.', 'Crown made of antlers', radius=130.0, mult=0.8, cooldown=1.5),
]

CAPS = {
    'rootquake': {'reload_time': {'min': 1.1}, 'length': {'max': 400.0}, 'lines': {'max': 5}, 'width': {'max': 52.0}},
    'wild_shape': {'wolf_rate': {'min': 0.45}, 'bear_taken': {'min': 0.3, 'max': 1.0}, 'stag_speed': {'max': 0.35}},
}
