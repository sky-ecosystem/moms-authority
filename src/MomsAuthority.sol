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

/// @title Authority for the Sky mom contracts: the chief, plus a set of buds (multisigs).
/// @notice Set as the `authority` of a mom in place of the chief. A caller is authorized if the
///         chief authorizes it (today: the spell holding the hat) or if it is a bud.
/// @dev A bud is authorized for every `dst` and every `sig`, exactly as the hat is.
///      The buds are administered by whoever the chief authorizes and by the pause proxy, and by
///      nobody else. The hat can add or remove buds immediately, with no pause delay; a regular
///      spell can do it after the delay.
contract MomsAuthority {
    // --- storage variables ---

    /// @notice Addresses authorized alongside the chief.
    mapping(address usr => uint256 allowed) public buds;

    // --- immutables ---

    /// @notice The chief that every call is forwarded to, and that administers the buds.
    AuthorityLike public immutable chief;
    /// @notice The pause proxy, which also administers the buds.
    address public immutable pauseProxy;

    // --- events ---

    event Kiss(address indexed usr);
    event Diss(address indexed usr);

    // --- modifiers ---

    /// @dev The pause proxy, or whoever the chief authorizes. Being a bud does not authorize
    ///      anything on this contract.
    modifier auth() {
        require(
            msg.sender == pauseProxy || chief.canCall(msg.sender, address(this), msg.sig),
            "MomsAuthority/not-authorized"
        );
        _;
    }

    // --- constructor ---

    /// @param chief_ The chief to forward to (`MCD_ADM`).
    /// @param pauseProxy_ The pause proxy (`MCD_PAUSE_PROXY`).
    constructor(address chief_, address pauseProxy_) {
        chief = AuthorityLike(chief_);
        pauseProxy = pauseProxy_;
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
    /// @dev For a caller that is not a bud this is the chief's own answer, as if the mom had asked
    ///      the chief directly. It reverts only if the chief's `canCall` reverts, which the chief
    ///      this was written for cannot do.
    function canCall(address src, address dst, bytes4 sig) external view returns (bool) {
        // The buds come first, so that a bud does not depend on the chief. `src` is forwarded
        // unchanged: the chief must see the mom's caller, not this contract.
        return buds[src] == 1 || chief.canCall(src, dst, sig);
    }
}
