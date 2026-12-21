# Bubble Trap — Wave A, first move

Proceeding after the owner's Phoenix Rise approval on 2026-11-03. This working brief is derived from the existing move inventory/handoff and current source; it is not represented as a new Claude-authored brief.

## Verified gameplay

Effect `BubbleBubbleTrap`, Bubble C, Signature. Projectile fan: Count 4, Spread 36 degrees, Delay 0.15 s, Range 70, Speed 70, Radius 3.5, base Damage 12, Cooldown 12. Each projectile independently selects the nearest owned enemy along its ray at cast time; hit is delayed by Delay + projected distance / Speed. It does not resolve world collisions. Floating lasts 1.4 s at Height 8, with 0.22 s descent and crash multiplier 2.2. Bosses resist lifting. Gameplay stays unchanged.

## Visual direction

Pastel cyan/pink/lilac soap film, bright crescent highlights, transparent center. A fast palm scoop/compression followed by a two-hand fan release at 0.15 s. Four wobbling membranes travel along the real fan rays; trapped enemies remain visible inside a larger membrane, which follows the actual root during lift/descent and pops into foam on release. Restrained caster-only camera nudge; no cutscene, FOV edits, or screen flash. High/Medium/Low keep four projectiles and trapped-enemy readability, reducing highlights and foam counts.

## Integration limits

Only new MoveEffects/Bubble, additive VFX helper and new pose data. Existing shared APIs stay compatible. Register the exact effect ID and use the existing Floating status hook. Server Floating currently has no source effect/theme attribute, and projectiles have no confirmed-impact event. Use cosmetic prediction from owned enemy snapshots/recent Bubble casts; preserve the generic Floating look when Bubble cannot be attributed. Request explicit FloatEffect/FloatTheme metadata from Claude for reliable attribution. Do not invent hits, damage, or force movement from VFX.

## Review gate

Build and verify this one move, update the manifest, and return it for owner review before starting Syrup or the rest of Wave A. Test registration, actual server lift/crash, fan timing/angles/range, misses, boss behavior, quality tiers, repeated/overlapping casts, disabled VFX, death/removal, camera policy and cleanup. Phone-emulator readability is separate from physical-device performance.
