// SPDX-License-Identifier: MIT
pragma solidity ^0.8.23;

contract CCNCarnival2025 {

    address public admin;

    constructor() {
        admin = msg.sender;
    }

    enum Day { Friday, Saturday, Sunday }

    struct Stall {
        string name;
        address payable owner;
        Day operatingUntil;
        uint256 balance;
        bool isRegistered;
        bool hasWithdrawn;
        bool isApproved;
    }

    struct Transaction {
        address user;
        uint256 amount;
        bool isRefund; // false = payment, true = refund
        uint256 timestamp;
    }

    mapping(address => Stall) public stalls;
    mapping(string => bool) private usedStallNames;
    mapping(address => mapping(address => uint256)) public payments;
    mapping(address => Transaction[]) public transactionHistory;

    event StallRegistered(address indexed owner, string name, Day operatingUntil);
    event PaymentMade(address indexed buyer, address indexed stallOwner, uint256 amount);
    event RefundIssued(address indexed stallOwner, address indexed buyer, uint256 amount);
    event FundsWithdrawn(address indexed stallOwner, uint256 amount);

    //  register a stall with unique name and valid duration
    function registerStall(string memory _name, uint8 _operatingUntilRaw) external {
        require(!stalls[msg.sender].isRegistered, "Registration failed: You have already registered a stall.");
        require(bytes(_name).length > 0, "Registration failed: Stall name is required.");
        require(_operatingUntilRaw <= uint8(Day.Sunday), "Registration failed: Invalid day. Must be 0 (Friday), 1 (Saturday), or 2 (Sunday).");

        Day _operatingUntil = Day(_operatingUntilRaw);

        string memory loweredName = toLower(_name);
        require(!usedStallNames[loweredName], "Registration failed: Stall name already taken. Use a unique name.");

        stalls[msg.sender] = Stall({
            name: _name,
            owner: payable(msg.sender),
            operatingUntil: _operatingUntil,
            balance: 0,
            isRegistered: true,
            hasWithdrawn: false,
            isApproved: false
        });

        usedStallNames[loweredName] = true;

        emit StallRegistered(msg.sender, _name, _operatingUntil);
    }

    function approveStall(address _stallOwner) external {
        require(msg.sender == admin, "Access denied: Only admin can approve stalls.");
        require(stalls[_stallOwner].isRegistered, "Approval failed: Stall not registered.");
        require(!stalls[_stallOwner].isApproved, "Approval failed: Stall is already approved.");

        stalls[_stallOwner].isApproved = true;
    }

    // Modifier: Only registered stall owners can call certain functions
    modifier onlyStallOwner() {
        require(
            stalls[msg.sender].isRegistered,
            "Access denied: You must be a registered stall owner to perform this action."
        );
        _;
    }

    // Modifier: Ensure the stall exists
    modifier stallMustExist(address _stallOwner) {
        require(
            stalls[_stallOwner].isRegistered,
            "Transaction failed: The specified stall owner is not registered."
        );
        _;
    }

    modifier stallMustBeApproved(address _stallOwner) {
        require(
            stalls[_stallOwner].isApproved,
            "Stall not approved by admin."
        );
        _;
    }

    // Public users make payments to any stall
    function makePayment(address _stallOwner)
        external
        payable
        stallMustExist(_stallOwner)
        stallMustBeApproved(_stallOwner)
    {
        require(
            msg.sender != _stallOwner,
            "Payment rejected: Stall owners cannot make payments to their own stall."
        );
        require(
            msg.value > 0,
            "Payment rejected: You must send more than 0 wei to complete the transaction."
        );

        stalls[_stallOwner].balance += msg.value;
        payments[msg.sender][_stallOwner] += msg.value;

        // log the payment transaction
        transactionHistory[_stallOwner].push(Transaction({
            user: msg.sender,
            amount: msg.value,
            isRefund: false,
            timestamp: block.timestamp
        }));

        emit PaymentMade(msg.sender, _stallOwner, msg.value);
    }

    //  Stall owners issue refunds to users
    function issueRefund(address _buyer, uint256 _amount)
        external
        onlyStallOwner
    {
        require(
            _buyer != address(0),
            "Refund failed: Invalid buyer address (zero address)."
        );
        require(
            _amount > 0,
            "Refund failed: Refund amount must be greater than zero."
        );
        require(
            payments[_buyer][msg.sender] >= _amount,
            "Refund failed: Requested amount exceeds total paid by this buyer."
        );

        payments[_buyer][msg.sender] -= _amount;
        stalls[msg.sender].balance -= _amount;

        payable(_buyer).transfer(_amount);

        //  log the refund transaction
        transactionHistory[msg.sender].push(Transaction({
            user: _buyer,
            amount: _amount,
            isRefund: true,
            timestamp: block.timestamp
        }));

        emit RefundIssued(msg.sender, _buyer, _amount);
    }

    //  Stall owners withdraw earnings
    function withdrawEarnings() external onlyStallOwner stallMustBeApproved(msg.sender) {
        Stall storage s = stalls[msg.sender];

        require(
            !s.hasWithdrawn,
            "Withdrawal rejected: You have already withdrawn your stall earnings."
        );
        require(
            s.balance > 0,
            "Withdrawal rejected: Your stall has no available funds to withdraw."
        );

        s.hasWithdrawn = true;
        uint256 payout = s.balance;
        s.balance = 0;

        s.owner.transfer(payout);
        emit FundsWithdrawn(msg.sender, payout);
    }

    //  Prevent accidental ETH transfers directly to contract
    receive() external payable {
        revert(
            "Direct transfers not allowed: Use makePayment() function to send ETH to a stall."
        );
    }

    //  get info about a stall
    function getStall(address _owner) public view returns (Stall memory) {
        return stalls[_owner];
    }

    //  check how much a buyer paid to a stall
    function getPaymentAmount(address _buyer, address _stallOwner) public view returns (uint256) {
        return payments[_buyer][_stallOwner];
    }

    // view all transactions (payments + refunds) for a specific stall
    function viewAllStallTransactions(address _stallOwner) public view returns (Transaction[] memory) {
        return transactionHistory[_stallOwner];
    }

    // view the latest transaction for a specific stall
    function viewLatestStallTransaction(address _stallOwner) public view returns (Transaction memory) {
        uint len = transactionHistory[_stallOwner].length;
        require(len > 0, "No transactions found for this stall.");
        return transactionHistory[_stallOwner][len - 1];
    }

    //  helper: convert string to lowercase
    function toLower(string memory str) internal pure returns (string memory) {
        bytes memory bStr = bytes(str);
        for (uint i = 0; i < bStr.length; i++) {
            if (uint8(bStr[i]) >= 65 && uint8(bStr[i]) <= 90) {
                bStr[i] = bytes1(uint8(bStr[i]) + 32);
            }
        }
        return string(bStr);
    }
}
