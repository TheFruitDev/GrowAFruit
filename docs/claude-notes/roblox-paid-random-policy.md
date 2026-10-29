---
name: roblox-paid-random-policy
description: Roblox paid-random-items rules that constrain this game's monetization (luck passes count)
metadata:
  type: reference
---

Roblox's paid-random-items policy (https://create.roblox.com/docs/production/monetization/paid-random-items, checked 2026-10-18): it covers random outcomes bought with Robux directly or indirectly, including in-game currency that can be bought with Robux. "Probability modifier items" (luck boosts, pity, rate-ups) are included: the effect must be numerically explained before purchase, and shown odds must update while active. Odds are shown as percentages summing to 100%. `PolicyService:GetPolicyInfoForPlayerAsync().ArePaidRandomItemsRestricted` flags users who must not get paid random mechanics. In Brazil, under-18 users are blocked entirely.

**How to apply:** for [[project-grow-a-fruit]], a 2× Luck pass must disclose numbers and be gated per player; avoid selling Coins for Robux so Mystery Seeds stay out of scope.
