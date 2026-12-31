# Guide to Combat

This guide walks you through the controls you need for your first fight, whether that is a [Team Combat](../gamemodes/Team_Combat.md) round or a raid in Nomads. The key names below assume **Hotkey Mode** (press **Tab** to switch). The full list is on the [Hotkeys](../Hotkeys.md) page.

## Before the shooting starts

1. **Check your role and objective.** Your job title, faction and the round briefing tell you what your team needs. If you were given a leadership role, read [Leading a Squad](Guide_to_Leadership.md).
2. **Look at your gear.** Examine your weapon (Shift-click it) to see its caliber, condition, fire selector setting and whether the safety is on. Check your pouches and webbing for spare magazines or rounds.
3. **Learn to reload before you need to.** Loading differs by era. The [Weapons guide](Guide_to_Weapons.md#reloading-mechanism) explains muskets, revolvers, bolt-actions and magazine-fed guns.
4. **Respect the grace period.** Barriers and timers keep the teams apart at round start. Stay with your team until the briefing says combat may begin.

## Intents

Your **intent** decides what your empty hand, or the item in it, does when you click someone. Change it with **1-4**, or cycle with **F** and **G**.

| Key | Intent | Empty-handed on another person |
| --- | --- | --- |
| 1 | **Help** | Shake them awake, or perform CPR when they are in critical condition or recently dead. A gun you are holding up will not fire reflexively on Help. |
| 2 | **Disarm** | Aim at the chest to shove them up to one tile away (10 stamina, then a 2 second recovery; the same person can't be shoved again for 3 seconds). Aim anywhere else to try to knock the item out of their hand. A loaded gun can go off in the struggle. |
| 3 | **Grab** | Grab them by the body part you are aiming at. Use the grab in your hand again to tighten it. Aim at an empty hand to hold their hand instead (see [Grabbing](#grabbing)). Grab intent on your *own* bleeding limb applies pressure to slow the bleeding. |
| 4 | **Harm** | Punch, or attack with the held weapon. |

Keep **Help** intent around teammates and switch to **Harm** only when you mean it.

Intent also decides what your body and your weapon do:

| | Help | Disarm | Grab | Harm |
| --- | --- | --- | --- | --- |
| **Walk into someone** | You pass each other if they are on Help too. Otherwise you stop. | You try to slip past without pushing them. Dexterity decides it. | You push them. If someone walks into *you*, you stand firm, which costs a little stamina. | You shoulder them aside and may leave them staggering. |
| **Resist a grab** | You try to pull free. | You twist, with the best odds of getting free. | You grab them back. Once you hold them too, Resist tries to pull free. | You strike the person holding you, which can loosen their hold. |
| **Click someone with a weapon in hand** | You hold back and nobody is hurt. | You go for a [takedown](#takedowns). | You strike, and you keep a firmer hold on what you carry. | You strike with full force. |

Standing firm also makes it harder for a sprinter to knock you over. You can't walk through friends while you do it.

### Takedowns

A weapon on **Disarm** intent is for stopping someone, not killing them. If you aim at the head or body, the blow goes for the arm or hand that holds their weapon instead. If their hands are empty, it goes for their legs so they can't run. If you aim at an arm or leg yourself, it stays where you aim.

These blows do about a third less damage and never cut an artery or take a limb off. They can put a joint out, knock the weapon from their hand or take their legs out from under them. The wounds still bleed, so treat your prisoner.

A gun follows the same rule. Clicking a distant person on Disarm shoots at their weapon arm or legs, though a stray bullet can still hit anything. Clicking someone beside you strikes them with the gun instead of firing it.

## Aiming at body parts

The targeting doll on your HUD chooses which body part your attacks aim for. Click it, or use the numpad:

| Numpad | Target |
| --- | --- |
| 8 | Head |
| 5 | Chest |
| 4 / 6 | Right arm / left arm |
| 2 | Groin |
| 1 / 3 | Right leg / left leg |

Head shots are deadlier but easier to miss. The chest is the most reliable target. Legs and arms slow and disarm an enemy without necessarily killing them.

A punch, blade, bullet or thrown object that lands on someone's **hand** can knock what that hand is holding to the ground. A harder hit makes it more likely. If they are gripping it tightly (see below), the blow breaks their grip instead, and the next one can knock it away.

## Combat stances

A combat stance lets your melee attacks choose the body part for you. The stance button sits beside the dodge and parry button on your HUD (next to the body figure on the Console HUD). Click it to step through the stances, or use **IC > Combat Stance** to pick one from a list. Every character starts in **Manual**.

| Stance | Where your attacks go |
| --- | --- |
| **Manual** | Wherever you aim on the targeting doll, as usual. |
| **Measured** | The best gap in their armour for the weapon you hold. |
| **Aggressive** | The head. |
| **Disarming** | The hand holding their weapon, then that arm. |
| **Low line** | The legs and feet. |
| **Guarded** | Mostly the chest, and back at the arm or leg that just hit you. |
| **Restrain** | Their weapon arm. With grab intent, it walks you through an arrest (see [Arresting someone](#arresting-someone)). |

The stance only chooses where you strike. It adds no accuracy and no damage, so a head swing still misses as often as an aimed one. Your swings, punches, kicks, grabs and shoves all follow it, and Help intent never does. The pick reads what you hold, what your opponent wears and where they last hit you; the more dexterous and skilled you are, the more often it picks the best spot. While a stance is on, the targeting doll flashes amber on each part it picks. Clicking the doll or a numpad target puts you back in Manual, and so does the random-target button. Examining someone shows the stance they are in.

### Automatic reactions

A well-trained fighter's stance can also react on its own. This needs weapon skill well above average for the weapon in your hand, or, bare-handed, dexterity well above average or a Student rank in an unarmed martial school. A Student of a weapon school also unlocks it with that school's weapon.

- **Measured** strikes the arm swinging at you, and that swing is spoiled.
- **Guarded** strikes back after you parry a blow, and after you are hit.
- **Aggressive** strikes back after you are hit.
- **Disarming** and **Low line** strike the arm reaching to grab you, and the grab fails.

A martial school's training reacts the same way when your hands are empty, you aren't on Help intent and you haven't clicked for two seconds. A Wing Chun student turns a punch to the chest aside, a boxer slips a punch to the head, a grappler sprawls out of a grab, and a hard-hand fighter blocks a punch and counters. Higher ranks react more often. A student of a weapon school does the same with the school's weapon in hand, parrying melee attacks with it.

A reaction only happens while you are standing, awake and free of any grab, and only against someone in front of you. It never answers someone else's reaction. Each one costs stamina and needs a few seconds before it can happen again.

## Grabbing

On Grab intent, an empty hand grabs whichever part of the person you are aiming at, such as their arm, leg or head. Use the grab in your hand to tighten it, and drop it to let go. The person you grab can break free with **Resist**; the tighter the grab, the harder that is. Their [intent](#intents) changes how they try. You can't grab a limb they no longer have.

**Holding hands:** aim at one of their hands while it is empty and grab it. If they are awake and standing, you hold hands, and each of you has the other's hand in yours. When you walk, they come along with you. Either of you can drop the hand to let go, or use it in hand to squeeze. If their hand is full, you grab them by the wrist instead.

Using your grab on a held hand tightens it into a firm grip. They can still use their other hand, but they can't walk away or simply let go: dropping the hand counts as a Resist, and only a successful Resist frees it. A hand can't be gripped any tighter than that. If they pass out, their hand slips free.

**Strength and dexterity** matter in a scuffle. A stronger person tightens a grab faster, breaks free of one more easily and shoves harder, while a more dexterous one blocks and dodges punches more often and is better at knocking things out of someone's hand. Between two evenly matched people the odds are the same as ever, and even a big difference only tilts them.

### Arresting someone

In the **Restrain** stance, with grab intent, each click on the person you are holding takes the next step of an arrest:

1. Grab them. The stance goes for their weapon arm.
2. Click them to take a firm hold.
3. Click again to twist their arm into a jointlock.
4. Click again to force them to the ground.
5. Click again to tie their hands. You need handcuffs, rope or other restraints in your free hand, on your belt or in a pocket.
6. If you carry legcuffs, click once more to bind their legs.
7. If you carry a muzzle or a length of tape, click again to gag them.
8. If you carry a blindfold, click again to blindfold them.

Each of the last three steps uses something from your free hand, belt or pockets and takes a couple of seconds; skip any you have nothing for. Then lead them by the grab, or click yourself to carry them over your shoulders. The Restrain stance never tightens a grab past a firm hold, so it can't choke anyone. If they break free, start again from the grab. Following an arrest through takes dexterity well above average or a Student rank in Grappling; without that, the grab works as usual.

## Stance and speed

Your HUD has two movement buttons: one for your stance and one for your speed.

**Stance.** Click the stance button to go lower (stand, crouch, prone); clicking it while prone stands you straight up. Right-click it to get back up one step. **,** drops you prone or stands you up, and **Shift+,** crouches or stands you up.

| Stance | What it does |
| --- | --- |
| **Stand** | You move at the speed you picked. |
| **Crouch** | Slower, and your footsteps make no sound. |
| **Prone** | You lie on your belly and crawl. You are silent and much harder to hit from more than three tiles away. |

**Speed.** Click the speed button to go walk, run, sprint and back to walk, and right-click it to step back. **.** does the same as a click, **M** toggles between walking and running, and **Shift+M** starts or stops a sprint. Picking a speed while crouched or prone stands you up at that speed. When you crouch or go prone, the walk or run you had is kept for when you stand up again.

| Speed | What it does |
| --- | --- |
| **Walk** | Normal pace and normal footstep noise. |
| **Run** | Faster, but drains stamina, food and water more quickly. |
| **Sprint** | The fastest pace, about a third faster than running, but it burns stamina four times as fast. You slow to a run when you are out of breath and can't sprint again until you have caught some of it back. The speed button shows Sprint while you sprint. |

When you take a defensive position, go prone. When you need to cross open ground quickly, run, and stop running before your stamina runs out. Save sprinting for short dashes.

**Reading a swing.** Each kind of weapon has its own attack movement. A sledgehammer comes straight down, a halberd chops and then drags back, a rapier lunges, a sabre cuts upward, and a spear held beside a shield goes over the shoulder.

**Sprinting into things.** Sprint into someone standing and you may knock them over, but you can go down too, or bounce off if they hold their ground. A stronger sprinter hits harder, and a nimble one keeps their feet more often. Sprint into a locked door, a closed gate or a barricade and you ram it with your shoulder, damaging it a little each time; a door you can open just opens, and one that is swinging shut flies back open without slowing you. Sprint into a loose crate or locker and you shove it along. Sprint straight into a wall or tree and you stop hard and may fall. Any collision ends your sprint and costs some stamina.

### Choosing your effort

Use **Stamina** in the IC tab to choose how hard you work at four activities. Each has three settings, and you can set them separately. Changing a setting costs nothing.

| Activity | What it changes |
| --- | --- |
| **Work** | Running while carrying someone over your shoulder, and each stroke of a hand pump. |
| **Movement** | Your running and sprinting pace. |
| **Power** | The damage of a deliberate melee swing. The swing costs stamina even if it misses. |
| **Footwork** | How quickly you get back up after being knocked down, and your chance to dodge while in dodge stance. |

- **Conserve** spends less stamina for a slower or weaker action. Your stamina recovers a little more slowly for a few seconds afterwards.
- **Balanced** is the usual pace and cost.
- **Push** spends more stamina for a faster or stronger action. When your stamina runs short, Push borrows from a small **reserve** shared by all four activities. While you have borrowed from it, a notch appears below your stamina bar. The reserve refills only once your normal stamina is full.

To get your breath back sooner, sit down. Stamina recovers half again as fast while you sit in a chair, on a bench or sofa, or in a passenger seat, and twice as fast on a padded seat such as a comfy chair or sofa. Driver's seats, gunner's seats and rowing benches are work, not rest.

## Firing a gun

- **Fire:** Hold the gun in your active hand on Harm intent and click a target.
- **Safety:** Press **C** (secondary activation) to toggle the safety on guns that have one. A gun will not fire with the safety on.
- **Fire selector:** Press **Z** (activate held object) to cycle firing modes on guns that have more than one, such as semi-automatic and automatic. On guns with a bolt or lever, **Z** works the action instead.
- **Scopes and iron sights:** Press **Space** to look down the sights or through a scope. This lets you see further in the direction you face.
- **Eject a magazine:** Type **Eject magazine** into the command bar, then insert a fresh magazine.
- **Attack the way you face:** **L** attacks the tile in front of you, which is handy when you cannot see your target clearly.

### Bows

Bows (primitive, short, long and compound) have two firing arcs. **Alt-click** the bow in your hand, or use **Toggle Firing Arc** from its right-click menu, to switch between them; examining the bow shows which one is set. Crossbows and slings always shoot direct.

- **Direct:** the arrow flies straight at what you click. On hilly maps it drops with range like a bullet: bows are sighted for about 5 tiles, so click higher on a more distant target.
- **Lobbed:** the arrow goes up in a high arc and comes down on the tile you click. It flies over walls, cover, people and buildings in the way, and only a hill taller than the arc stops it. It is slower and less precise: it can land a tile or two away from where you aimed, more so at long range or if you have just moved, and a moving target can step out from under it. It can hit the person standing where it lands, usually in the head, chest or arms, but a roofed tile takes it on the roof. You cannot lob from under a roof.

### Carrying loose rounds and arrows

You can hold a handful of loose ammunition in one hand: up to 10 cartridges, musket balls or shells, 6 arrows or bolts, or 3 atlatl darts or sling stones. Rockets and other heavy rounds are carried one at a time.

1. Hold one round, then click another of the same kind (in your other hand or on the floor next to you) to make a handful. Only identical rounds go together, so iron and flint arrows, or regular and AP cartridges, stay in separate handfuls.
2. Click more of them with the handful to add them. Clicking rounds on the floor picks up every matching one on that tile, as many as fit.
3. With your other hand empty, click the handful to take one out. The last one becomes a plain round again.
4. Click a gun, bow or crossbow with the handful to load one round from it, or click a magazine or clip to fill it.

A loose handful is easy to drop. If you are knocked down or stunned, the rounds can scatter on the ground around you, and you will have to pick them up again.

**Tightening your grip:** use the handful in your hand (**Z**), or use **IC > Tighten or Loosen Grip** for whatever is in your active hand. A tight grip keeps the handful in your hand when you fall or are stunned, but you cannot take rounds out, add more or load from it until you loosen your grip the same way. Dropping it, or a hard enough blow to that hand, loosens it.

### Holding someone up

Press **J** (Toggle Gun Mode) to switch between firing and **aiming**. In aiming mode, clicking a person points your gun at them instead of shooting. They are warned to make no sudden moves, and if they move or act, you pull the trigger reflexively (unless you are on Help intent). Use this to take prisoners or stop a fleeing suspect. You cannot aim while handcuffed, and you stop aiming if you lose sight of the target or fall down.

## Grenades

1. Hold the grenade and press **Z** to light or prime it. The message tells you how many seconds you have, usually about five.
2. Throw mode turns on automatically. Click where you want it to land.
3. Get into cover or go prone. Prone players are harder for shrapnel to hit at a distance.

You can also press **R** to toggle throw mode for any item. With a grenade in hand, **C** sets it as a booby trap on your tile instead, which takes about ten seconds. See [Grenades](Guide_to_Weapons.md#grenades-and-what-to-do-with-them) for each grenade type.

## Melee

Melee is decided by your combat settings on the HUD, explained in full in [Character & Skills](Guide_to_Character.md#combat):

- **Tactic (N):** Aim, Charge, Defend or Rush.
- **Defense (V):** Parry, which works best with a shield or a large weapon, or Dodge, which works best with a small weapon or none.
- **Secondary attack (U, middle mouse):** Bite, Kick or Jump.

If you are sparring with a friend, turn on **Pulling punches** in the IC tab so unarmed hits do no harm.

### Protecting your hands

A bare-knuckle punch can hurt your own hand. Most punches land safely, but now and then you bruise your knuckles, and a hard punch to someone's head or to armor can break your hand. Punching an animal carries the same risk.

Anything worn on your hands cushions the blow, and better gloves protect more:

| On your hands | Protection |
| --- | --- |
| Nothing, a ring or a watch | None |
| Latex gloves | Very little |
| Ordinary cloth gloves | Some |
| Cloth hand wraps, leather or fur gloves | Good |
| Leather hand wraps, armored gauntlets | Very good |
| Boxing gloves | Complete |

To make hand wraps, hold cloth, wool cloth or leather, switch to **grab** intent, aim at one of your hands and click yourself. One sheet wraps both hands in a couple of seconds. Your hands have to be bare first. The wraps stay on until you take them off or drop them, and then they turn back into the same sheet of cloth or leather.

Pulled punches never hurt your hand.

You can also toughen your knuckles over time on a makiwara post, a gravel pail or bare rock. See [Hardening your hands](Guide_to_Exercise.md#hardening-your-hands).

### Charges, braced spears and shield walls

- **Mounted charge:** ride a horse straight in one direction for four steps with a spear, pike or halberd in your active hand, and you strike the first person standing in your path. The blow hits hard, knocks them down and drives them back a tile. A shield facing you can turn it aside. Turning or slowing down loses the charge.
- **Brace:** with a spear, pike or halberd in hand, use **Brace** in the IC tab and face the oncoming riders. For ten seconds, or until you move, a horse charging into you runs onto your point: the horse is hurt and its rider is thrown to the ground. A deployed sarissa or pike counts as braced the whole time.
- **Shield wall:** a shield blocks more often for every comrade standing right beside you, to your left or right, who also holds a shield and faces the same way, up to two. This works against blows, arrows and crossbow bolts alike, so keep the line straight and shoulder to shoulder.
- **Beating your shield:** use a shield in your hand to beat on it. It is loud and does no harm.

## Cover

- **Trenches** are the best protection on many maps. Someone standing in a trench can only be hit in the head by a shooter at a distance, and someone prone in a trench cannot be hit by distant fire at all. See [Trenches & Fortifications](Guide_to_Trenches.md).
- **Sandbags and barricades** reduce your chance of being hit but do not make you invulnerable.
- **Walls** are not always safe. Bullets can penetrate thin walls, so do not assume a wall stops incoming fire.
- **Trees** don't hide anyone. You can see past them like open ground, and standing beside a trunk or climbing a tree doesn't hide you either. Trees don't stop bullets aimed at the tree.
- **Climbing a tree** lets you see far and keeps you out of reach. With grab intent and a free hand, click a tree or palm next to you (or right-click it and choose Climb Tree); it takes a few seconds. Small trees are too small to climb. You sit up at the top of the tree among its leaves, with only your head showing over them. From the branches you see over walls and other treetops, your view opens out a little wider over a few seconds, and Look into Distance (Space) reaches 8 tiles farther the way you face. While you are looking out, the movement keys turn your view to another side instead of climbing down; press Space again to stop looking. Wolves, bears and most other animals can't climb and lose interest in you, but panthers, jaguars, snakes and gorillas can follow you up. Nobody on the ground can punch, stab, grab or pull you while you are up there, and you can't hit them either; guns, bows and thrown things still reach both ways. Press a movement key, grab the tree again or use IC > Climb Down to climb back down. Being stunned or knocked out, or the tree being cut down, drops you to the ground.
- **Riding on top of a vehicle** works much like a tree. With grab intent and a free hand, click a roofed car, truck, bus, tank or train car from the tile beside it (or right-click it and choose Climb Onto Roof); it takes a few seconds. From a seat under a tank hatch, use IC > Climb Through Hatch instead. On top you can walk across the roof, you ride along when the vehicle drives or turns, and you see over walls. On a train you can walk along the roofs from car to car; flatbeds and gun cars have no roof. Nobody inside or on the ground can punch, stab or grab you, but people on the same roof can, and shots aimed at you hit you before the vehicle's walls. Walking off the edge is a jump: you land at once beside the vehicle and take a little damage. IC > Climb Down is the careful way down, back through the hatch when you stand on one. Being stunned or knocked out, the roof under you being destroyed, a crash or a hard turn at speed, or passing under a building's roof throws you off. A **covered** double-decker bus keeps its upper deck passengers in: they go up and down only by its stairs and are not thrown off.
- **Turning out of a hatch:** a tank's commander or gunner can use IC > Turn Out to stand up in the hatch over their seat without leaving it. Only your head and shoulders show above the turret. You see over walls, your view widens a little and Look into Distance reaches further, but shots aimed at you hit you before the armour. You keep the periscope or the gun controls. IC > Turn In ducks back down. Getting out of the seat, being knocked out or driving under a roof or a building's upper floor also puts you back inside, and you cannot turn out under a roof. A gunner standing at a roof gun mount on a car or truck sees out the same way.
- **Human shields:** a person held in a neck grab or tighter takes the bullets aimed at you. Expect your enemies to know this too.

## When you are hit

1. Get out of the line of fire first. Crawl if you must.
   If you are knocked down, click yourself on help intent (or use Resist) to push yourself back up sooner. It takes a few seconds, costs stamina, and fails if you are hit or knocked down again meanwhile. You can't do it while stunned, pinned, in heavy pain or without a working arm and leg, and you have to catch your breath for 15 seconds between tries.
2. Find what is wrong: examine yourself (Shift-click your character) to check your injuries.
3. Stop bleeding. Apply a bandage or gauze to the bleeding limb, or use Grab intent with an empty hand on yourself to hold the wound while you wait for a medic. Each hand can hold one bleed. In an emergency, rope or twine ties a [makeshift tourniquet](Guide_to_Medical.md#severed-arteries-and-tourniquets).
4. Call for a medic over the radio or by shouting. The [Medical guide](Guide_to_Medical.md#first-aid) explains treatment.

If you die, check the round's rules before leaving; some scenarios let you rejoin after a delay.

### How people fall

Whoever is knocked down or killed falls the way they were hit, and stays lying that way until they are moved into a bed, crawl or get up. A body can tell you what happened:

- The head usually points away from where the shot, the blow or the explosion came from.
- Somebody hit in the belly curls up on their side. A blow to the legs takes them from under you, so the head can point toward the attacker.
- Runners go down further along the way they ran.
- On a hill people fall and slide downhill. With a wall right behind them they may end up sitting against it.
- Hunger, poison and bleeding let people sink down where they stand.

There is some chance in every fall, so treat it as a hint and not as proof.

## Carrying the wounded

You can carry a downed person (lying down, unconscious or dead) over your shoulders, which is much faster than dragging them:

1. Grab them, then use the grab in your hand once to make it an aggressive grab.
2. Click **yourself** with the grab. After about 3 seconds you sling them over your shoulders.
3. Walk them to safety. Running while carrying someone tires you out faster.
4. Click yourself with the grab again to put them down, or drop the grab.

The carry ends on its own if the person stands up or if you fall. You cannot tighten your grip on someone you are carrying.

## Working with your team

- Stay near your squad leader. If your faction uses squads, the **Find Squad Leader** command points you towards them.
- Read squad and faction announcements; they carry your orders.
- Do not shoot at people you cannot identify. Uniforms tell you who is on which side, and your bullets can hit teammates who step into your line of fire.
- Share ammunition and leave supply crates for teammates who join late.
