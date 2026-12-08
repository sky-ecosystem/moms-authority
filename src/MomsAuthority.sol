// SPDX-FileCopyrightText: © 2026 Dai Foundation <www.daifoundation.org>
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// This program is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
// GNU Affero General Public License for more details.
//
// You should have received a copy of the GNU Affero General Public License
// along with this program.  If not, see <https://www.gnu.org/licenses/>.

pragma solidity ^0.8.24;

interface AuthorityLike {
    function canCall(address src, address dst, bytes4 sig) external view returns (bool);
}

/// @title Authority for the Sky mom contracts: another authority (e.g. the chief), plus a set of
///        buds (e.g. multisigs).
/// @notice Set as the `authority` of a mom in place of the one it forwards to. A caller is
///         authorized if that `authority` authorizes it (e.g. the spell holding the chief's hat)
///         or if it is a bud.
/// @dev A bud is authorized for every `dst` and every `sig`.
///      The buds are administered by the owner (e.g. the pause proxy) and by whoever the
///      `authority` authorizes, and by nobody else. With the pause proxy and the chief: the hat
///      can add or remove buds immediately, with no pause delay, and a regular spell can do it
///      after the delay.
contract MomsAuthority {
    // --- storage variables ---

    /// @notice Addresses authorized in addition to those the `authority` authorizes.
    mapping(address usr => uint256 allowed) public buds;

    // --- immutables ---

    /// @notice The owner (e.g. the pause proxy), which administers the buds.
    address public immutable owner;
    /// @notice The authority (e.g. the chief) that every call is forwarded to. Whoever it
    ///         authorizes on this contract also administers the buds.
    AuthorityLike public immutable authority;

    // --- events ---

    event Kiss(address indexed usr);
    event Diss(address indexed usr);

    // --- modifiers ---

    /// @dev The owner, or whoever the `authority` authorizes. Being a bud does not authorize
    ///      anything on this contract.
    modifier auth() {
        require(
            msg.sender == owner || authority.canCall(msg.sender, address(this), msg.sig), "MomsAuthority/not-authorized"
        );
        _;
    }

    // --- constructor ---

    /// @param owner_ The owner (e.g. the pause proxy, `MCD_PAUSE_PROXY`).
    /// @param authority_ The authority to forward to (e.g. the chief, `MCD_ADM`).
    constructor(address owner_, address authority_) {
        owner = owner_;
        authority = AuthorityLike(authority_);
    }

    // --- administration ---

    /// @notice Makes `usr` a bud.
    function kiss(address usr) external auth {
        buds[usr] = 1;
        emit Kiss(usr);
    }

    /// @notice Removes `usr` from the buds.
    function diss(address usr) external auth {
        buds[usr] = 0;
        emit Diss(usr);
    }

    // --- authority ---

    /// @notice Whether `src` may call the function `sig` on the mom `dst`.
    /// @dev For a caller that is not a bud this is the `authority`'s own answer, as if the mom had
    ///      asked it directly. It reverts only if the `authority`'s `canCall` reverts (the chief's
    ///      cannot).
    function canCall(address src, address dst, bytes4 sig) external view returns (bool) {
        // The buds come first, so that a bud does not depend on the `authority`. `src` is
        // forwarded unchanged: the `authority` must see the mom's caller, not this contract.
        return buds[src] == 1 || authority.canCall(src, dst, sig);
    }
}
