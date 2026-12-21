# Bubble Trap — first version ready for review

Built 2026-11-03 after owner approval of Phoenix Rise. Installed MoveEffects/Bubble, VFX/VFXBubble and VFX/BubblePose. The only shared-helper change resets Name and Reflectance when acquiring a pooled Part so soap surfaces cannot affect Ember's reused Parts. No gameplay/core edits; nine protected source files unchanged.

Four transparent soap spheres with cyan/pink sheen and white crescent highlights; fast upper-body two-palm release at 0.15 s; four -18/-6/+6/+18 degree rays at existing 70 stud/s, 70 range and 3.5 radius; server-driven prison follows actual lift and descent, then foam pop. Death now also pops. No screen flash, FOV changes, root motion or added movement locks. Existing Bubble sound events are reused.

Final runtime tests passed all three quality tiers, measured fan angles, non-caster camera, ten overlapping cosmetic casts, timeout, death foam, target removal, disabled VFX and pooled-property reset. All returned zero owned scopes/Parts/Beams/emitters/lights. Four-miss path peaks: High 28 Parts / 60 Beams / 0 emitters / 1 light; Medium 20/44/0/0; Low 12/24/0/0. Tests are in tests.json; source test_bubble.client.luau.

Actual server tests in the isolated test store confirmed damage, Floating and eight-stud lift (42.7 -> 50.7), descent/crash damage, live prison and foam pop. Phone Low review used the iPhone 17 Pro simulator, LandscapeLeft, reported 750 x 381 viewport. phone-review.jpg is a frozen review copy containing captured effects and the visible enemy body; it is not a video. The membrane is particularly subtle in night lighting; owner should assess contrast. HUD was hidden; not a mobile-UI audit. gameplay-phone.json contains the sampled observations.

Limits: Floating source effect metadata is missing; attribution uses recent Bubble casts/predicted victims by owner, preserving the existing generic look when unclaimed. Optional FloatingEffect is supported if Claude adds it. No physical-phone FPS, real multi-client network test, actual boss cast or full camera-lock/angle matrix in this pass. No claim of complete production/launch QA. Await owner review before Syrup.

All review fixtures disappeared on Stop. Studio left in Edit, device simulator reset to default, DataStoreName restored and confirmed PlayerData_v1. No place published. The asset/integration manifest contains source paths, actual IDs, measured results and Requests to Claude.
