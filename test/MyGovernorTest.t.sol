// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {Test} from "forge-std/Test.sol";
import {MyGovernor} from "../src/MyGovernor.sol";
import {Box} from "../src/Box.sol";
import {TimeLock} from "../src/TimeLock.sol";
import {GovToken} from "../src/GovToken.sol";
import {console} from "forge-std/console.sol";

contract MyGovernorTest is Test {
    MyGovernor public governor;
    Box public box;
    TimeLock public timelock;
    GovToken public govToken;

    address public USER = makeAddr("user");
    uint256 public constant INITIAL_SUPPLY = 100 ether;

    uint256 public constant MIN_DELAY = 3600; // 1 hour after the vote passes
    uint256 public constant ONE_HOUR = 3600; // 1 hour after the vote passes
    uint256 public constant VOTE_DELAY = 1; // HOW many blocks until the vote is active
    uint256 public constant VOTE_PERIOD = 50400; // A week
    address[] proposers;
    address[] executors;
    uint256[] values;
    bytes[] calldatas;
    address[] targets;

    function setUp() public {
        govToken = new GovToken(USER, INITIAL_SUPPLY);
        vm.prank(USER);
        govToken.delegate(USER);
        timelock = new TimeLock(ONE_HOUR, proposers, executors, USER);
        governor = new MyGovernor(govToken, timelock);

        governor = new MyGovernor(govToken, timelock);
        bytes32 proposerRole = timelock.PROPOSER_ROLE();
        bytes32 executorRole = timelock.EXECUTOR_ROLE();
        // bytes32 adminRole = timelockTIMELOCK_ADMIN_ROLE();

        timelock.grantRole(proposerRole, address(governor));
        timelock.grantRole(executorRole, address(0));
        // timelock.revokeRole(adminRole, msg.sender);

        box = new Box(address(timelock));
        // box.transferOwnership(address(timelock));
    }

    // function testStore() public {
    //     uint256 newNumber = 42;
    //     box.store(newNumber);
    //     assert(box.getNumber() == newNumber);
    // }

    function testCanUpdateBoxWithoutGovernance() public {
        vm.expectRevert();
        box.store(1);
    }

    function testGovernanceUpdatesBox() public {
        uint256 valueToStore = 888;
        string memory description = "Store 888";
        bytes memory encodedFunctionCall = abi.encodeWithSignature("store(uint256)", valueToStore);
        values.push(0);
        calldatas.push(encodedFunctionCall);
        targets.push(address(box));

        uint256 proposalId = governor.propose(targets, values, calldatas, description);
        console.log("Proposal ID: ", proposalId);
        console.log("Proposal STATE: ", uint256(governor.state(proposalId)));

        vm.warp(block.timestamp + VOTE_DELAY + 1);
        vm.roll(block.number + VOTE_DELAY + 1);

        console.log("Proposal ID: ", proposalId);
        console.log("Proposal STATE: ", uint256(governor.state(proposalId)));

        //  Pending,
        // Active,
        // Canceled,
        // Defeated,
        // Succeeded,
        // Queued,
        // Expired,
        // Executed
        assert(uint256(governor.state(proposalId)) == 1);

        // vm.expectRevert();
        // vm.prank(timelock);
        // box.store(1);

        // 2. VOTE
        string memory reason = "I want to store 888";
        uint8 voteWay = 1;
        vm.prank(USER);
        governor.castVoteWithReason(proposalId, voteWay, reason);
        console.log("Proposal ID: ", proposalId);
        console.log("Proposal STATE: ", uint256(governor.state(proposalId)));

        // change the timestamp of a block.
        vm.warp(block.timestamp + VOTE_PERIOD + 1);
        vm.roll(block.number + VOTE_PERIOD + 1);

        // 3. QUEUE  THE TX
        bytes32 descriptionHash = keccak256(abi.encodePacked(description));
        governor.queue(targets, values, calldatas, descriptionHash);

        // change the timestamp of a block.
        vm.warp(block.timestamp + MIN_DELAY + 1);
        vm.roll(block.number + MIN_DELAY + 1);

        // 4. Execute
        governor.execute(targets, values, calldatas, descriptionHash);

        assert(box.getNumber() == valueToStore);
        console.log("Box Value:", box.getNumber());
    }
}
