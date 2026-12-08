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

import {Test, stdStorage, StdStorage} from "forge-std/Test.sol";
import {MomsAuthority, AuthorityLike} from "../src/MomsAuthority.sol";
import {MomsAuthorityDeploy} from "../deploy/MomsAuthorityDeploy.sol";
import {MomsAuthorityInit} from "../deploy/MomsAuthorityInit.sol";

interface ChainlogLike {
    function getAddress(bytes32 key) external view returns (address);
    function list() external view returns (bytes32[] memory);
}

interface ChiefLike {
    function hat() external view returns (address);
    function live() external view returns (uint256);
}

interface MomLike {
    function owner() external view returns (address);
    function authority() external view returns (address);
    function setAuthority(address authority) external;
}

interface PauseLike {
    function delay() external view returns (uint256);
    function proxy() external view returns (address);
    function plot(address usr, bytes32 tag, bytes calldata fax, uint256 eta) external;
    function exec(address usr, bytes32 tag, bytes calldata fax, uint256 eta) external returns (bytes memory);
}

interface SplitterMomLike {
    function stop() external;
}

interface SplitterLike {
    function hop() external view returns (uint256);
}

/// What a regular spell would run through the pause, as the pause proxy.
contract InitAction {
    function execute(address authority, address[] calldata buds) external {
        MomsAuthorityInit.init(authority, buds);
    }
}

/// Stands in for a mom's target: accepts any call and returns one zero word.
contract AnyTarget {
    fallback() external {
        assembly {
            mstore(0, 0)
            return(0, 0x20)
        }
    }
}

/// Runs against mainnet state, with the real chief, pause and moms. The authority is deployed
/// with `MomsAuthorityDeploy` and installed with `MomsAuthorityInit`.
///
///     ETH_RPC_URL=<mainnet rpc> forge test
contract MomsAuthorityTest is Test {
    using stdStorage for StdStorage;

    event Kiss(address indexed usr);
    event Diss(address indexed usr);

    ChainlogLike internal constant CHAINLOG = ChainlogLike(0xdA0Ab1e0017DEbCd72Be8599041a2aa3bA7e740F);
    bytes internal constant CAN_CALL = abi.encodeWithSelector(AuthorityLike.canCall.selector);
    bytes4 internal constant SIG = bytes4(keccak256("stop()"));

    /// One `auth` function of one mom.
    struct Case {
        string name;
        address mom;
        bytes data;
        // The mom's revert reason when the caller is not authorized.
        string notAuthorized;
    }

    struct Outcome {
        bool ok;
        bytes ret;
    }

    address internal pauseProxy;
    address internal chief;
    address internal hat;
    address internal multisig = makeAddr("multisig");
    address internal stranger = makeAddr("stranger");

    address[] internal moms;
    Case[] internal cases;
    MomsAuthority internal momsAuthority;

    function setUp() public {
        vm.createSelectFork(vm.envString("ETH_RPC_URL"));

        pauseProxy = _log("MCD_PAUSE_PROXY");
        chief = _log("MCD_ADM");
        hat = ChiefLike(chief).hat();
        assertEq(ChiefLike(chief).live(), 1, "chief not live");
        assertTrue(hat != address(0), "no hat");

        momsAuthority = MomsAuthority(MomsAuthorityDeploy.deploy());

        // All 14 `auth` functions of the ten moms. `any` stands in for the target they act on.
        address any = address(new AnyTarget());
        bytes32 ilk = "ETH-A";
        _case("CLIPPER_MOM", "ClipperMom", "setBreaker(address,uint256,uint256)", abi.encode(any, 2, 1 hours));
        _case("DIRECT_MOM", "D3MMom", "disable(address)", abi.encode(any));
        _case("LINE_MOM", "LineMom", "wipe(bytes32)", abi.encode(ilk));
        _case("LITE_PSM_MOM", "DssLitePsmMom", "halt(address,uint8)", abi.encode(any, 2));
        _case("OSM_MOM", "osm-mom", "stop(bytes32)", abi.encode(ilk));
        _case("PAS_MOM", "PASMom", "stop()", "");
        _case("PAS_MOM", "PASMom", "pause()", "");
        _case("SPBEAM_MOM", "SPBEAMMom", "halt(address)", abi.encode(any));
        _case("SPLITTER_MOM", "SplitterMom", "stop()", "");
        _case("STARKNET_ESCROW_MOM", "L1EscrowMom", "refuse(address)", abi.encode(any));
        _case("STUSDS_MOM", "StUsdsMom", "dissRateSetterBud(address,address)", abi.encode(any, any));
        _case("STUSDS_MOM", "StUsdsMom", "haltRateSetter(address)", abi.encode(any));
        _case("STUSDS_MOM", "StUsdsMom", "zeroCap(address)", abi.encode(any));
        _case("STUSDS_MOM", "StUsdsMom", "zeroLine(address)", abi.encode(any));
    }

    // --- helpers ---

    function _log(bytes32 key) internal view returns (address) {
        return CHAINLOG.getAddress(key);
    }

    /// Adds a case: a call to the function `sig` of the mom at chainlog `key`. `prefix` is what
    /// that mom puts before `/not-authorized` in its revert reason.
    function _case(string memory key, string memory prefix, string memory sig, bytes memory args) internal {
        address mom = _log(bytes32(bytes(key)));
        if (moms.length == 0 || moms[moms.length - 1] != mom) moms.push(mom);
        cases.push(
            Case({
                name: string.concat(key, ".", sig),
                mom: mom,
                data: abi.encodePacked(bytes4(keccak256(bytes(sig))), args),
                notAuthorized: string.concat(prefix, "/not-authorized")
            })
        );
    }

    /// What happens when `who` makes the call. State is rolled back afterwards.
    function _try(address who, Case memory c) internal returns (Outcome memory o) {
        uint256 snapshot = vm.snapshotState();
        vm.prank(who);
        (o.ok, o.ret) = c.mom.call(c.data);
        vm.revertToState(snapshot);
    }

    /// Whether the mom refused the caller: it reverted with exactly its "not authorized" reason.
    function _blocked(Outcome memory o, Case memory c) internal pure returns (bool) {
        return !o.ok && keccak256(o.ret) == keccak256(abi.encodeWithSignature("Error(string)", c.notAuthorized));
    }

    function _same(Outcome memory a, Outcome memory b) internal pure returns (bool) {
        return a.ok == b.ok && keccak256(a.ret) == keccak256(b.ret);
    }

    function _buds() internal view returns (address[] memory buds) {
        buds = new address[](1);
        buds[0] = multisig;
    }

    /// Runs the init as the pause proxy. External, so that a revert can be expected.
    function initAsPauseProxy(address authority_, address[] memory buds) external {
        vm.startPrank(pauseProxy);
        MomsAuthorityInit.init(authority_, buds);
        vm.stopPrank();
    }

    /// The pause proxy adds the multisig, without touching the moms.
    function _kissMultisig() internal {
        vm.prank(pauseProxy);
        momsAuthority.kiss(multisig);
    }

    function _setHat(address hat_) internal {
        stdstore.target(chief).sig("hat()").checked_write(hat_);
    }

    function _setLive(uint256 live) internal {
        stdstore.target(chief).sig("live()").checked_write(live);
    }

    function _canCall(address src) internal view returns (bool) {
        return momsAuthority.canCall(src, moms[0], SIG);
    }

    /// `who` can add and remove a bud.
    function _assertCanAdminister(address who) internal {
        address usr = makeAddr("usr");

        vm.expectEmit(true, true, true, true, address(momsAuthority));
        emit Kiss(usr);
        vm.prank(who);
        momsAuthority.kiss(usr);
        assertEq(momsAuthority.buds(usr), 1);

        vm.expectEmit(true, true, true, true, address(momsAuthority));
        emit Diss(usr);
        vm.prank(who);
        momsAuthority.diss(usr);
        assertEq(momsAuthority.buds(usr), 0);
    }

    /// `who` can remove a bud, and cannot add one.
    function _assertCanOnlyDiss(address who) internal {
        address usr = makeAddr("usr");
        vm.prank(pauseProxy);
        momsAuthority.kiss(usr);

        vm.expectEmit(true, true, true, true, address(momsAuthority));
        emit Diss(usr);
        vm.prank(who);
        momsAuthority.diss(usr);
        assertEq(momsAuthority.buds(usr), 0);

        vm.prank(who);
        vm.expectRevert("MomsAuthority/only-owner");
        momsAuthority.kiss(usr);
    }

    /// `who` can neither add nor remove a bud.
    function _assertCannotAdminister(address who) internal {
        vm.startPrank(who);
        vm.expectRevert("MomsAuthority/only-owner");
        momsAuthority.kiss(stranger);
        vm.expectRevert("MomsAuthority/not-authorized");
        momsAuthority.diss(multisig);
        vm.stopPrank();
    }

    // --- deploy ---

    /// The deploy library takes the chief and the pause proxy from the chainlog, and gives the
    /// deployer nothing.
    function test_deploy() public {
        assertEq(momsAuthority.owner(), pauseProxy);
        assertEq(address(momsAuthority.authority()), chief);
        assertEq(momsAuthority.buds(address(this)), 0);
        assertFalse(_canCall(address(this)));
        _assertCannotAdminister(address(this));
    }

    // --- administration ---

    /// Only the pause proxy adds buds. The pause proxy and the hat remove them. Nobody else does
    /// either, not even a bud.
    function test_admin() public {
        _assertCanAdminister(pauseProxy);
        _assertCanOnlyDiss(hat);

        _kissMultisig();
        _assertCannotAdminister(stranger);
        _assertCannotAdminister(multisig);
        _assertCannotAdminister(chief); // the chief contract is not the hat
        _assertCannotAdminister(_log("MCD_PAUSE")); // the pause is not its proxy
        _assertCannotAdminister(address(momsAuthority));

        assertEq(momsAuthority.buds(multisig), 1);
    }

    function test_admin_hatChanges() public {
        _kissMultisig();
        address newHat = makeAddr("newHat");
        _setHat(newHat);

        _assertCannotAdminister(hat);
        _assertCanOnlyDiss(newHat);
    }

    /// For `diss`, the chief is asked about the caller, the authority and the function being
    /// called. For `kiss` it is not asked at all.
    function test_admin_forwardsCallerTargetAndSelector() public {
        _kissMultisig();
        vm.expectCall(
            chief, abi.encodeCall(AuthorityLike.canCall, (hat, address(momsAuthority), momsAuthority.diss.selector))
        );
        vm.prank(hat);
        momsAuthority.diss(multisig);

        // A chief that approves a caller for `kiss` gives it nothing.
        vm.mockCall(
            chief,
            abi.encodeCall(AuthorityLike.canCall, (stranger, address(momsAuthority), momsAuthority.kiss.selector)),
            abi.encode(true)
        );
        _assertCannotAdminister(stranger);

        // A chief that approves a caller for `diss` lets it remove buds, and no more.
        vm.mockCall(
            chief,
            abi.encodeCall(AuthorityLike.canCall, (stranger, address(momsAuthority), momsAuthority.diss.selector)),
            abi.encode(true)
        );
        _assertCanOnlyDiss(stranger);
    }

    // --- canCall ---

    function test_canCall() public {
        assertTrue(_canCall(hat));
        assertFalse(_canCall(multisig));
        assertFalse(_canCall(stranger));
        assertFalse(_canCall(address(0)));
        assertFalse(_canCall(chief));
        assertFalse(_canCall(address(momsAuthority)));
        // The pause proxy administers the buds, but is not one: on the moms it is the owner.
        assertFalse(_canCall(pauseProxy));

        // Buds are independent of each other.
        address other = makeAddr("other");
        vm.startPrank(pauseProxy);
        momsAuthority.kiss(multisig);
        momsAuthority.kiss(other);
        assertTrue(_canCall(multisig));
        assertTrue(_canCall(other));
        momsAuthority.diss(multisig);
        assertFalse(_canCall(multisig));
        assertTrue(_canCall(other));
        vm.stopPrank();
    }

    /// A new hat takes over from the old one. The buds are not affected.
    function test_canCall_hatChanges() public {
        _kissMultisig();
        address newHat = makeAddr("newHat");
        _setHat(newHat);

        assertFalse(_canCall(hat));
        assertTrue(_canCall(newHat));
        assertTrue(_canCall(multisig));
    }

    function test_canCall_forwardsArgumentsUnchanged() public {
        vm.expectCall(chief, abi.encodeCall(AuthorityLike.canCall, (hat, moms[0], SIG)));
        assertTrue(momsAuthority.canCall(hat, moms[0], SIG));

        // A chief that approves exactly one caller, target and selector approves nothing else.
        vm.mockCall(chief, abi.encodeCall(AuthorityLike.canCall, (stranger, moms[0], SIG)), abi.encode(true));
        assertTrue(momsAuthority.canCall(stranger, moms[0], SIG));
        assertFalse(momsAuthority.canCall(multisig, moms[0], SIG));
        assertFalse(momsAuthority.canCall(stranger, moms[1], SIG));
        assertFalse(momsAuthority.canCall(stranger, moms[0], bytes4(0)));
    }

    /// For any input, the answer is the chief's answer, or yes for a bud.
    function testFuzz_canCall(address src, address dst, bytes4 sig, address hat_, address bud, bool kissed, bool live)
        public
    {
        if (kissed) {
            vm.prank(pauseProxy);
            momsAuthority.kiss(bud);
        }
        _setHat(hat_);
        _setLive(live ? 1 : 0);

        assertEq(momsAuthority.canCall(src, dst, sig), (live && src == hat_) || (kissed && src == bud));
    }

    // --- a chief that cannot answer ---

    /// The chief in use cannot revert in `canCall`. If one did, a bud and the pause proxy would not
    /// be affected, because they are checked before the chief is asked; for everybody else the
    /// chief's revert comes through.
    function test_chiefReverts() public {
        _kissMultisig();
        vm.mockCallRevert(chief, CAN_CALL, "boom");

        assertTrue(_canCall(multisig));
        _assertCanAdminister(pauseProxy);

        vm.expectRevert(bytes("boom"));
        momsAuthority.canCall(hat, moms[0], SIG);

        vm.prank(hat);
        vm.expectRevert(bytes("boom"));
        momsAuthority.diss(multisig);
        assertEq(momsAuthority.buds(multisig), 1);
    }

    // --- init ---

    /// The init puts every mom on the new authority, authorizes the buds it is given and adds the
    /// chainlog key. `MCD_PAUSE`, which also has the chief as authority, is left alone.
    function test_init() public {
        address pause = _log("MCD_PAUSE");
        for (uint256 i; i < moms.length; i++) {
            assertEq(MomLike(moms[i]).owner(), pauseProxy);
            assertEq(MomLike(moms[i]).authority(), chief);
        }

        uint256 snapshot = vm.snapshotState();

        this.initAsPauseProxy(address(momsAuthority), new address[](0));
        assertEq(momsAuthority.buds(multisig), 0);
        assertEq(_log("MOMS_AUTHORITY"), address(momsAuthority));
        assertEq(MomLike(pause).authority(), chief);
        for (uint256 i; i < moms.length; i++) {
            assertEq(MomLike(moms[i]).owner(), pauseProxy);
            assertEq(MomLike(moms[i]).authority(), address(momsAuthority));
        }

        vm.revertToState(snapshot);

        this.initAsPauseProxy(address(momsAuthority), _buds());
        assertEq(momsAuthority.buds(multisig), 1);
    }

    /// The init's list of moms is the chainlog's: every key ending in `_MOM`, and no other.
    function test_init_coversEveryChainlogMom() public {
        // One `eth_call` at the chain head: reading the list through the fork fetches its 500
        // storage slots one by one.
        bytes memory list = vm.rpc(
            "eth_call",
            string.concat(
                '[{"to":"',
                vm.toString(address(CHAINLOG)),
                '","data":"',
                vm.toString(abi.encodeCall(ChainlogLike.list, ())),
                '"},"latest"]'
            )
        );
        bytes32[] memory keys = abi.decode(list, (bytes32[]));
        assertGt(keys.length, 400);

        this.initAsPauseProxy(address(momsAuthority), _buds());

        uint256 found;
        for (uint256 i; i < keys.length; i++) {
            if (!_endsWithMom(keys[i])) continue;
            found++;
            assertEq(MomLike(_log(keys[i])).authority(), address(momsAuthority), string(abi.encodePacked(keys[i])));
        }
        assertEq(found, moms.length);
        assertEq(found, 10);
    }

    function _endsWithMom(bytes32 key) internal pure returns (bool) {
        uint256 len;
        while (len < 32 && key[len] != 0) len++;
        return len >= 4 && key[len - 4] == "_" && key[len - 3] == "M" && key[len - 2] == "O" && key[len - 1] == "M";
    }

    function test_init_reverts() public {
        address wrongOwner = address(new MomsAuthority(makeAddr("otherProxy"), chief));
        vm.expectRevert("MomsAuthorityInit/owner-mismatch");
        this.initAsPauseProxy(wrongOwner, _buds());

        address wrongAuthority = address(new MomsAuthority(pauseProxy, makeAddr("otherChief")));
        vm.expectRevert("MomsAuthorityInit/authority-mismatch");
        this.initAsPauseProxy(wrongAuthority, _buds());

        // Only the moms' owner can run it.
        InitAction action = new InitAction();
        vm.expectRevert();
        action.execute(address(momsAuthority), _buds());

        // A mom whose authority is no longer the chief stops the whole init.
        vm.prank(pauseProxy);
        MomLike(moms[moms.length - 1]).setAuthority(address(0));
        vm.expectRevert("MomsAuthorityInit/authority-not-chief");
        this.initAsPauseProxy(address(momsAuthority), _buds());
    }

    /// A regular spell: the hat schedules the init in the real pause, and after the delay it runs
    /// as the pause proxy.
    function test_init_regularSpell() public {
        PauseLike pause = PauseLike(_log("MCD_PAUSE"));
        assertEq(pause.proxy(), pauseProxy);

        address action = address(new InitAction());
        bytes memory fax = abi.encodeCall(InitAction.execute, (address(momsAuthority), _buds()));
        uint256 eta = block.timestamp + pause.delay();

        vm.prank(hat);
        pause.plot(action, action.codehash, fax, eta);

        vm.warp(eta);
        pause.exec(action, action.codehash, fax, eta);

        assertEq(momsAuthority.buds(multisig), 1);
        for (uint256 i; i < moms.length; i++) {
            assertEq(MomLike(moms[i]).authority(), address(momsAuthority));
        }
    }

    // --- on the moms ---

    /// Today the hat gets past every mom's check and the multisig does not. After the init, on
    /// all 14 functions: the hat's call does exactly what it did before, the multisig's call does
    /// exactly what the hat's does, and anyone else is still refused.
    function test_moms() public {
        Outcome[] memory before = new Outcome[](cases.length);
        for (uint256 i; i < cases.length; i++) {
            Case memory c = cases[i];
            before[i] = _try(hat, c);
            assertFalse(_blocked(before[i], c), string.concat(c.name, ": hat blocked"));
            assertTrue(_blocked(_try(multisig, c), c), string.concat(c.name, ": multisig not blocked before"));
        }

        this.initAsPauseProxy(address(momsAuthority), _buds());

        for (uint256 i; i < cases.length; i++) {
            Case memory c = cases[i];
            assertTrue(_same(_try(hat, c), before[i]), string.concat(c.name, ": hat outcome changed"));
            assertTrue(_same(_try(multisig, c), before[i]), string.concat(c.name, ": multisig differs from hat"));
            assertTrue(_blocked(_try(stranger, c), c), string.concat(c.name, ": stranger not blocked"));
            emit log_named_string(c.name, before[i].ok ? "ran to completion" : "past the auth check, then reverted");
        }
    }

    /// A new hat takes over the old hat's powers, as it does today. The multisig keeps its own.
    function test_moms_hatChanges() public {
        this.initAsPauseProxy(address(momsAuthority), _buds());
        address newHat = makeAddr("newHat");
        _setHat(newHat);

        for (uint256 i; i < cases.length; i++) {
            Case memory c = cases[i];
            assertTrue(_blocked(_try(hat, c), c), string.concat(c.name, ": old hat not blocked"));
            assertFalse(_blocked(_try(newHat, c), c), string.concat(c.name, ": new hat blocked"));
            assertFalse(_blocked(_try(multisig, c), c), string.concat(c.name, ": multisig blocked"));
        }
    }

    /// A misbehaving multisig is removed by the hat, with no delay. The hat cannot add another.
    function test_moms_hatRemovesBud() public {
        this.initAsPauseProxy(address(momsAuthority), _buds());

        vm.startPrank(hat);
        momsAuthority.diss(multisig);
        vm.expectRevert("MomsAuthority/only-owner");
        momsAuthority.kiss(makeAddr("replacement"));
        vm.stopPrank();

        for (uint256 i; i < cases.length; i++) {
            Case memory c = cases[i];
            assertTrue(_blocked(_try(multisig, c), c), string.concat(c.name, ": multisig not blocked"));
            assertFalse(_blocked(_try(hat, c), c), string.concat(c.name, ": hat blocked"));
        }
    }

    /// If the chief's `canCall` reverted, the hat's calls to the moms would fail, and the multisig's
    /// would go through as before.
    function test_moms_chiefReverts() public {
        this.initAsPauseProxy(address(momsAuthority), _buds());

        Outcome[] memory expected = new Outcome[](cases.length);
        for (uint256 i; i < cases.length; i++) {
            expected[i] = _try(multisig, cases[i]);
        }

        vm.mockCallRevert(chief, CAN_CALL, "boom");

        for (uint256 i; i < cases.length; i++) {
            Case memory c = cases[i];
            assertFalse(_try(hat, c).ok, string.concat(c.name, ": hat not blocked"));
            assertTrue(_same(_try(multisig, c), expected[i]), string.concat(c.name, ": multisig affected"));
        }
    }

    /// One real stop, end to end: the multisig disables the splitter, with no delay.
    function test_moms_budStopsSplitter() public {
        SplitterMomLike splitterMom = SplitterMomLike(_log("SPLITTER_MOM"));
        SplitterLike splitter = SplitterLike(_log("MCD_SPLIT"));
        assertLt(splitter.hop(), type(uint256).max);

        this.initAsPauseProxy(address(momsAuthority), _buds());

        vm.prank(multisig);
        splitterMom.stop();
        assertEq(splitter.hop(), type(uint256).max);
    }
}
