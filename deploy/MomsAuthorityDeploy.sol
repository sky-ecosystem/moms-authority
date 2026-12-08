// SPDX-License-Identifier: AGPL-3.0-or-later

pragma solidity ^0.8.24;

import "../src/MomsAuthority.sol";

interface ChainlogLike {
    function getAddress(bytes32 key) external view returns (address);
}

library MomsAuthorityDeploy {
    ChainlogLike internal constant CHAINLOG = ChainlogLike(0xdA0Ab1e0017DEbCd72Be8599041a2aa3bA7e740F);

    /// @notice Deploys the authority with the chainlog's pause proxy (`MCD_PAUSE_PROXY`) as its
    ///         owner and the chainlog's chief (`MCD_ADM`) as its authority. The deployer keeps no
    ///         rights on it, so there is nothing to hand over afterwards.
    function deploy() internal returns (address authority) {
        authority = address(new MomsAuthority(CHAINLOG.getAddress("MCD_PAUSE_PROXY"), CHAINLOG.getAddress("MCD_ADM")));
    }
}
