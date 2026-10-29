# Animation requests for ChatGPT / Blender

Paste **Part 1** first (the technical rules), then one batch from Part 2 at a time.
Start with **Batch A**: those are the animations players see every few seconds, so they matter most.

---

## Part 1: rules for every animation (paste this first)

> I'm making animations for a Roblox game called "Grow a Fruit for Power", a colorful anime-style fighting simulator for kids (think Blox Fruits / Anime Fighting Simulator energy, but bouncy and readable). Please help me animate a **standard Roblox R15 character** in Blender (import the rig with the official Roblox Blender plugin or an R15 dummy exported from Roblox Studio).
>
> Rules:
> - **Rig:** standard R15. Bone/part names: HumanoidRootPart, LowerTorso, UpperTorso, Head, LeftUpperArm, LeftLowerArm, LeftHand, RightUpperArm, RightLowerArm, RightHand, LeftUpperLeg, LeftLowerLeg, LeftFoot, RightUpperLeg, RightLowerLeg, RightFoot. Don't rename or add bones.
> - **30 fps.** Keep the exact length I give for each animation; the game's hit timing depends on it.
> - **No root motion:** HumanoidRootPart never moves or rotates. The game moves the character itself. Lunges, hops and crouches happen by moving/rotating LowerTorso only, and the feet should end where they started.
> - **Style:** snappy and exaggerated. Strong anticipation (wind-up), a fast strike, a clear 1–2 frame "hold" on the impact pose, then a quick recovery. Big readable silhouettes, because the camera is far away. Use overshoot and follow-through; no stiff linear tweens.
> - **"Impact" frame:** I list when the hit should land. The arm or leg must be fully extended at exactly that time.
> - **Attacks** start and end in a neutral fighting stance (feet shoulder width, knees slightly bent, fists up near the chest) so they chain smoothly. Looping animations must loop seamlessly (first frame = last frame).
> - **Export:** FBX, armature + animation only (no mesh needed), one animation per file, named exactly as I list (e.g. `Brawler_JabR.fbx`).
>
> If you can't run Blender yourself, write a **Blender Python script** that loads the R15 armature already in my scene and inserts all the keyframes, one script per animation, with comments for each keyframe.

---

## Part 2: the animations

Length is in seconds; "impact" is when the hit lands.

### Batch A: basic attacks (most important, seen constantly)

**Brawler** style (fists): Ember, Magma, Stone, Gravity, Magnet
1. `Brawler_JabR` (0.22 s, impact 0.09 s, *Action*): quick right straight punch. Left fist stays guarding the face, slight torso twist into the punch, small step-in lean.
2. `Brawler_JabL` (0.22 s, impact 0.09 s, *Action*): mirror of JabR with the left fist.
3. `Brawler_PalmThrust` (0.38 s, impact 0.18 s, *Action*): finisher. Pull both hands back to the right hip (chi-charge pose), then thrust both open palms forward together at chest height in a deep front stance. Hold the pose for 2 frames.

**Kicker** style (legs + speed): Breeze, Volt, Tempest, Thunderbird
4. `Kicker_KickR` (0.26 s, impact 0.12 s, *Action*): fast right roundhouse to chest height, arms swinging for balance, slight hop on the standing foot.
5. `Kicker_KickL` (0.26 s, impact 0.12 s, *Action*): mirror with the left leg.
6. `Kicker_SpinKick` (0.42 s, impact 0.24 s, *Action*): finisher. Full 360° spinning back kick (LowerTorso spins, not the root), right leg extended at the end, arms flung out.

**Mage** style (spellcaster): Prism, Gem, Echo, Rift, Cosmic, Aurora, Eclipse
7. `Mage_CastR` (0.28 s, impact 0.12 s, *Action*): right hand flicks forward with fingers open, like throwing an energy orb. Left hand stays near the chest, body slightly sideways.
8. `Mage_CastL` (0.28 s, impact 0.12 s, *Action*): mirror with the left hand.
9. `Mage_CastTwo` (0.45 s, impact 0.25 s, *Action*): finisher / beam. Both hands come together at the chest (charging), then push forward side by side like a Kamehameha. Wide stance, slight backward lean from recoil.

**Nature** style (whips and sweeps): Sprout, Bramble, Venom, Syrup, Bubble, Frost, Dune
10. `Nature_SweepR` (0.30 s, impact 0.14 s, *Action*): wide horizontal right-arm sweep from the left shoulder out to the right, like lashing a vine whip. Torso rotates with it.
11. `Nature_SweepL` (0.30 s, impact 0.14 s, *Action*): mirror.

### Batch B: skills (special moves)

12. `Skill_Throw` (0.48 s, impact 0.26 s, *Action*): baseball-style overhand throw of a fireball/boulder with the right arm. Big wind-up, step forward with the left foot.
13. `Skill_Dash` (0.36 s, impact 0.08 s, *Action*): low forward lunge, body leaning ~40° forward, fist leading. Hold the lean until near the end.
14. `Skill_GroundSlam` (0.60 s, impact 0.32 s, *Action*): small hop (LowerTorso up ~1.5 studs), both fists raised overhead, then slam down into a crouch with both fists hitting the ground.
15. `Skill_Eruption` (0.78 s, impact 0.45 s, *Action*): ultimate. Crouch low gathering power (arms crossed, shaking), then explode upward: arms flung wide, head back, chest out.
16. `Skill_CastUp` (0.60 s, impact 0.30 s, *Action*): summoning from the sky. Both arms rise straight up, then sweep down forward to "call down" the attack.
17. `Skill_CastDown` (0.45 s, impact 0.22 s, *Action*): one hand slams palm-first onto the ground in a kneeling pose (ground eruption).
18. `Skill_Spin` (0.55 s, impact 0.30 s, *Action*): mage spin. Arms out, a full 360° twirl on the spot (LowerTorso), ending in a pose with one hand forward.
19. `Skill_Stomp` (0.50 s, impact 0.28 s, *Action*): raise the right knee high, then stomp down hard, slight crouch on impact, arms out for balance.
20. `Skill_Leap` (0.40 s, impact 0.20 s, *Action*): kicker jump-kick. Tuck both knees mid-air (LowerTorso up ~2 studs), then extend the right leg forward in a flying kick.
21. `Skill_Glide` (0.36 s, impact 0.10 s, *Action*): mage dash. Lean forward smoothly, arms trailing behind like a superhero flying, feet together.

### Batch C: everything else

22. `Hover_Loop` (2.0 s loop, *Movement*): standing on a floating board/cloud. Slight forward lean, knees soft, arms relaxed and slightly back like surfing, a gentle 0.2-stud bob and small sway. Must loop seamlessly.
23. `Absorb` (4.0 s, *Action*): absorbing a fruit's power. Hold the fruit in both hands at the chest (0–1 s), raise it overhead (1–2 s), pull it into the chest while the body shakes with energy and the knees bend (2–3.5 s), then a power-up flex with arms out wide (3.5–4 s).
24. `NPC_Idle` (4.0 s loop, *Idle*): friendly shopkeeper/quest-giver idle. Weight shifts side to side, occasionally looks left and right, hands relaxed or clasped behind the back.
25. `NPC_Talk` (2.5 s, *Action*): played when a player talks to an NPC. Wave hello with the right hand, then an open-palm "let me tell you something" gesture.
26. `Victory` (1.5 s, *Action*): after beating a boss. Fist pump to the sky with a small jump, then a confident pose.

---

## Part 3: when you have them

1. In Roblox Studio open **Avatar → Animation Editor**, select an R15 dummy, then **⋯ → Import → From FBX Animation**, and pick the file.
2. Check it plays right, then **⋯ → Publish to Roblox**. Publish under the **same account (or group) that owns the game**, or Roblox won't let it play.
3. Send me the list of names + asset IDs (e.g. `Brawler_JabR = 1234567890`) and I'll wire them in. Anything without an ID keeps using the current animation, so you can send them a few at a time.
