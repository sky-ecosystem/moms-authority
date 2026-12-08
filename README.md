# Moms Authority

An `authority` for the Sky "mom" contracts that authorizes the chief, as today, and also a set of multisigs (`buds`). A bud can call the moms' emergency functions without waiting for the governance pause delay.

## How it works

Each mom asks its `authority` whether a caller may use its emergency (`auth`) functions. Today that authority is the chief (`MCD_ADM`), which says yes only to the spell holding the hat. `MomsAuthority` takes the chief's place, and keeps the chief as its own `authority`:

```solidity
function canCall(address src, address dst, bytes4 sig) external view returns (bool) {
    return buds[src] == 1 || authority.canCall(src, dst, sig);
}
```

- The hat keeps exactly the powers it has today: the call is forwarded to the chief unchanged.
- A bud is authorized on every mom and every `auth` function, as the hat is.

## Administration

`kiss(usr)` adds a bud and `diss(usr)` removes one. Both can be called by:

- the `hat`, with no delay, so that a misbehaving multisig can be removed at once;
- the pause proxy (the `owner`), so that a regular spell can do it after the delay.

There are no `wards` and no deployer rights, and a bud cannot add or remove buds. The `owner` (the pause proxy) and the `authority` (the chief) are immutable: a new pause proxy or a new chief means deploying a new `MomsAuthority`.
