// SPDX-License-Identifier: AGPL-3.0-or-later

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
    function chief() external view returns (address);
    function pauseProxy() external view returns (address);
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
        require(MomsAuthorityLike(authority).chief() == chief, "MomsAuthorityInit/chief-mismatch");
        require(
            MomsAuthorityLike(authority).pauseProxy() == CHAINLOG.getAddress("MCD_PAUSE_PROXY"),
            "MomsAuthorityInit/pause-proxy-mismatch"
        );

        // Note: of these moms, `CLIPPER_MOM` is the only one that can do more than disable
        // something: `setBreaker` can also lower a clipper's breaker, which turns liquidations
        // back on. The risk of giving the buds that power needs to be assessed.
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
