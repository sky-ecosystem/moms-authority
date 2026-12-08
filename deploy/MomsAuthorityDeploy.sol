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
