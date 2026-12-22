from ._common import option as E

OPTIONS = [
    # Three-Chord Lute (behavior 'bard_lute')  A = Shredder, B = Power Chord
    E('bard_lute', 'a', 1, 'crescendo', 'Crescendo', 'Every bounce makes a note hit 40% harder, up to 4 times the damage.', 'Music notes growing larger left to right', gain=0.4, max_mult=4.0),
    E('bard_lute', 'a', 1, 'call_and_response', 'Call and Response', 'Spent notes fly back to you. Catch one and your next attack plays an extra note (up to 2).', 'Open hand catching a glowing note', catch_radius=34.0, max_bonus=2, home_mult=0.25),
    E('bard_lute', 'a', 2, 'earworm', 'Earworm', 'A tune sticks in the toughest enemy for 6s, hurting it and everything near it. When it dies the tune jumps on.', 'Worm wearing headphones, curled in an ear', life=6.0, every=0.8, mult=0.6, radius=60.0, jump_range=200.0, max_jumps=4),
    E('bard_lute', 'a', 2, 'feedback', 'Feedback', 'Quick notes fly in pairs. Where two cross paths, they blow up.', 'Two notes colliding in a jagged burst', cross_dist=28.0, radius=52.0, mult=0.7),
    E('bard_lute', 'b', 1, 'drum_roll', 'Drum Roll', 'The chord bursts three times, marching forward.', 'War drum with three shock rings', steps=3, stride=52.0, gap=0.16, mult=0.7),
    E('bard_lute', 'b', 1, 'standing_wave', 'Standing Wave', 'Each chord leaves a wall of humming strings for 3s that stops shots and slows whatever crosses it.', 'Vibrating lute strings stretched like a fence', length=130.0, life=3.0, max_walls=3, slow=0.5, mult=0.25),
    E('bard_lute', 'b', 2, 'showstopper', 'Showstopper', 'Every 6th chord stuns everything on screen for 1.2s (bosses immune).', 'Jester bowing in a spotlight', every=6, radius=420.0, stun=1.2),
    E('bard_lute', 'b', 2, 'encore', 'Encore', 'A chord that kills 5 or more replays itself on the next big pack, up to 3 times.', 'Roses thrown at a lute', kills=5, max_chain=3),
    # Fancy Footwork (behavior 'footwork')  A = Dance Fever, B = Crowd Pleaser
    E('fancy_footwork', 'a', 1, 'pirouette', 'Pirouette', 'On-beat steps become a quick dodge that slips through enemies unharmed.', 'Curled-toe boot spinning on its tip', distance=64.0),
    E('fancy_footwork', 'a', 1, 'double_time', 'Double Time', 'At full Groove the beat comes twice as fast.', 'Metronome with a blurred arm', period_mult=0.5),
    E('fancy_footwork', 'a', 2, 'mosh_pit', 'Mosh Pit', '8 on-beat steps in a row whirl nearby enemies around you for 5s.', 'Raised fists in a swirl', steps=8, life=5.0, radius=130.0, mult=0.6, spin=3.4),
    E('fancy_footwork', 'a', 2, 'grand_finale', 'Grand Finale', 'Stand still at full Groove to spend it all on one huge blast.', 'Firework bursting out of a lute', hold=0.5, radius=175.0, mult=5.0),
    E('fancy_footwork', 'b', 1, 'pied_piper', 'Pied Piper', 'Dancers follow you in a line for 2s longer, and each one takes one hit for you.', 'Pan pipes with tiny goblins behind', extra_time=2.0, block_range=90.0),
    E('fancy_footwork', 'b', 1, 'tip_jar', 'Tip Jar', 'Enemies killed while dancing drop a heart that heals 3%.', 'Upturned jester cap full of hearts', heal_pct=0.03, max_tips=8, life=8.0),
    E('fancy_footwork', 'b', 2, 'flash_mob', 'Flash Mob', 'A dancer that dies passes the dance to two more enemies.', 'Three goblins striking the same pose', spread=2, range=140.0, max_gen=3, max_dancers=12),
    E('fancy_footwork', 'b', 2, 'dance_off', 'Dance-Off', 'Challenges a nearby elite: 3 on-beat steps deal it massive damage.', 'Two dancers back to back under a crown', steps=3, time=9.0, range=280.0, mult=6.0, elite_pct=0.35, boss_pct=0.03, cooldown=6.0),
]

CAPS = {
    'bard_lute': {'reload_time': {'min': 0.75}, 'bounces': {'max': 8}, 'radius': {'max': 95.0}, 'notes': {'max': 5}},
    'fancy_footwork': {'groove_speed': {'max': 0.10}, 'dance_time': {'max': 3.2}, 'dancers': {'max': 6}, 'step_radius': {'max': 95.0}},
}
