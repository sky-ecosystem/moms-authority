// SPDX-License-Identifier: AGPL-3.0-or-later

pragma solidity ^0.8.24;

interface AuthorityLike {
    function canCall(address src, address dst, bytes4 sig) external view returns (bool);
}

/// @title Authority for the Sky mom contracts: the chief, plus a set of buds (multisigs).
/// @notice Set as the `authority` of a mom in place of the chief. A caller is authorized if the
///         chief authorizes it (today: the spell holding the hat) or if it is a bud.
/// @dev A bud is authorized for every `dst` and every `sig`, exactly as the hat is.
///      The buds are administered by whoever the chief authorizes, and by nobody else: the hat
///      can add or remove a bud at once, without the pause delay.
contract MomsAuthority {
    // --- storage variables ---

    /// @notice Addresses authorized alongside the chief.
    mapping(address usr => uint256 allowed) public buds;

    // --- immutables ---

    /// @notice The chief that every call is forwarded to, and that administers the buds.
    address public immutable chief;

    // --- events ---

    event Kiss(address indexed usr);
    event Diss(address indexed usr);

    // --- modifiers ---

    /// @dev Asks the chief only. Being a bud does not authorize anything on this contract.
    modifier auth() {
        require(_chiefCanCall(msg.sender, address(this), msg.sig), "MomsAuthority/not-authorized");
        _;
    }

    // --- constructor ---

    /// @param chief_ The chief to forward to (`MCD_ADM`).
    constructor(address chief_) {
        chief = chief_;
    }

    // --- administration ---

    /// @notice Authorizes `usr` alongside the chief.
    function kiss(address usr) external auth {
        buds[usr] = 1;
        emit Kiss(usr);
    }

    /// @notice Removes the authorization of `usr`.
    function diss(address usr) external auth {
        buds[usr] = 0;
        emit Diss(usr);
    }

    // --- authority ---

    /// @notice Whether `src` may call the function `sig` on the mom `dst`.
    /// @dev Never reverts, whatever the chief does: a revert here would revert every `auth` call on
    ///      every mom that uses this contract.
    function canCall(address src, address dst, bytes4 sig) external view returns (bool) {
        // Checked first, so that a bud does not depend on the chief being live.
        if (buds[src] == 1) return true;

        // `src` is forwarded unchanged: the chief must see the mom's caller, not this contract.
        return _chiefCanCall(src, dst, sig);
    }

    /// @dev The chief's answer. A chief call that fails, or whose return data does not start with
    ///      a word equal to 1 (`true`), counts as a no. Never reverts.
    function _chiefCanCall(address src, address dst, bytes4 sig) internal view returns (bool) {
        (bool ok, bytes memory ret) = chief.staticcall(abi.encodeCall(AuthorityLike.canCall, (src, dst, sig)));
        // Decoded as `uint256`, because decoding a value above 1 as `bool` reverts.
        return ok && ret.length >= 32 && abi.decode(ret, (uint256)) == 1;
    }
}
