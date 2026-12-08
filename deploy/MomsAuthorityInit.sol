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

interface ChainlogLike {
    function getAddress(bytes32 key) external view returns (address);
    function setAddress(bytes32 key, address addr) external;
}

interface MomLike {
    function authority() external view returns (address);
    function setAuthority(address authority) external;
}

interface MomsAuthorityLike {
    function owner() external view returns (address);
    function authority() external view returns (address);
    function kiss(address usr) external;
}

library MomsAuthorityInit {
    ChainlogLike internal constant CHAINLOG = ChainlogLike(0xdA0Ab1e0017DEbCd72Be8599041a2aa3bA7e740F);

    /// @notice Makes `authority` the authority of every mom in the chainlog, authorizes `buds`
    ///         on it and adds it to the chainlog as `MOMS_AUTHORITY`.
    /// @dev To be run by the pause proxy, from a spell. `MCD_PAUSE` also has the chief as its
    ///      authority, and is left alone on purpose.
    /// @param authority The `MomsAuthority` to install.
    /// @param buds The multisigs to authorize. May be empty.
    function init(address authority, address[] memory buds) internal {
        address chief = CHAINLOG.getAddress("MCD_ADM");

        // Sanity checks
        require(
            MomsAuthorityLike(authority).owner() == CHAINLOG.getAddress("MCD_PAUSE_PROXY"),
            "MomsAuthorityInit/owner-mismatch"
        );
        require(MomsAuthorityLike(authority).authority() == chief, "MomsAuthorityInit/authority-mismatch");

        // Warning: A bud can call every emergency function of every mom, with no delay. Some of
        // these actions can potentially cause some harm on their own, not only stop something.
        // For example:
        //
        // - `ClipperMom.setBreaker` can lower a breaker and turn liquidations back on, and its
        //   delay can switch off the permissionless `tripBreaker`.
        // - Stopping an OSM leaves a stale price in use.
        // - `D3MMom.disable` forces a D3M to withdraw its liquidity.
        // - `LineMom.wipe` also removes the ilk from the auto-line.
        // - Functions that take a target address act on any contract the mom is a ward of.
        //
        // This risk is accepted in exchange for being able to react quickly in an emergency. A
        // misbehaving bud can be removed immediately by the hat, or by the pause proxy after the
        // delay.
        _setAuthority("CLIPPER_MOM", chief, authority);
        _setAuthority("DIRECT_MOM", chief, authority);
        _setAuthority("LINE_MOM", chief, authority);
        _setAuthority("LITE_PSM_MOM", chief, authority);
        _setAuthority("OSM_MOM", chief, authority);
        _setAuthority("PAS_MOM", chief, authority);
        _setAuthority("SPBEAM_MOM", chief, authority);
        _setAuthority("SPLITTER_MOM", chief, authority);
        _setAuthority("STARKNET_ESCROW_MOM", chief, authority);
        _setAuthority("STUSDS_MOM", chief, authority);

        for (uint256 i; i < buds.length; i++) {
            MomsAuthorityLike(authority).kiss(buds[i]);
        }

        CHAINLOG.setAddress("MOMS_AUTHORITY", authority);
    }

    /// @dev Replaces the chief with `authority` on one mom. Reverts if the mom's authority is not
    ///      the chief, so that a mom set up differently is not changed without notice.
    function _setAuthority(bytes32 key, address chief, address authority) private {
        MomLike mom = MomLike(CHAINLOG.getAddress(key));
        require(mom.authority() == chief, "MomsAuthorityInit/authority-not-chief");
        mom.setAuthority(authority);
    }
}
