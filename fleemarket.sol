// SPDX-License-Identifier: MIT
pragma solidity ^0.7.6;
pragma experimental ABIEncoderV2;

contract SimpleFleaMarket {
    enum State { OnSale, Reserved, Sold }

    // 가격은 milli-ETH(= 0.001 ETH) 정수로 저장 (1 ~ 100)
    // Wei 변환 시: priceWei = priceMilliEth * 1e15
    struct Listing {
        uint256 id;
        address payable seller;
        string category;
        string product;
        uint256 priceMilliEth; // 1 == 0.001 ETH, 100 == 0.1 ETH
        State state;
    }

    struct PurchaseInfo {
        address payable buyer;
        string shippingAddress;
        bool shipped;
        bool isReceived;
    }

    Listing[] private listings;
    mapping(uint256 => PurchaseInfo) private orders;

    event Listed(uint256 indexed id, address indexed seller, uint256 priceMilliEth);
    event Purchased(uint256 indexed id, address indexed buyer, uint256 priceWei);
    event Shipped(uint256 indexed id, address indexed seller);
    event Received(uint256 indexed id, address indexed buyer, uint256 paidToSellerWei);

    /* -------------------- Helpers -------------------- */
    function _milliEthToWei(uint256 m) internal pure returns (uint256) {
        // 1 milli-ETH = 10^15 wei
        return m * (10**15);
    }

    function priceWeiOf(uint256 id) public view returns (uint256) {
        require(id < listings.length, "invalid id");
        return _milliEthToWei(listings[id].priceMilliEth);
    }

    /* -------------------- Create / Read -------------------- */
    function listItem(
        string memory category,
        string memory product,
        uint256 priceMilliEth  // 1~100 (0.001~0.1 ETH)
    ) external returns (uint256 id) {
        require(priceMilliEth >= 1 && priceMilliEth <= 100, "price must be 0.001~0.1 ETH");

        id = listings.length;
        listings.push(Listing({
            id: id,
            seller: msg.sender,
            category: category,
            product: product,
            priceMilliEth: priceMilliEth,
            state: State.OnSale
        }));

        emit Listed(id, msg.sender, priceMilliEth);
    }

    function getListing(uint256 id) external view returns (Listing memory) {
        require(id < listings.length, "invalid id");
        return listings[id];
    }

    function getAllListings() external view returns (Listing[] memory) {
        return listings;
    }

    function listingsCount() external view returns (uint256) {
        return listings.length;
    }

    function getPurchaseInfo(uint256 id) external view returns (PurchaseInfo memory) {
        require(id < listings.length, "invalid id");
        return orders[id];
    }

    /* -------------------- Buy / Escrow Flow -------------------- */
    function purchase(uint256 id, string calldata shippingAddress) external payable {
        require(id < listings.length, "invalid id");
        Listing storage item = listings[id];
        require(item.state == State.OnSale, "not on sale");

        uint256 mustPay = _milliEthToWei(item.priceMilliEth);
        require(msg.value == mustPay, "incorrect price");
        require(msg.sender != item.seller, "seller cannot buy own item");

        item.state = State.Reserved;
        orders[id] = PurchaseInfo({
            buyer: msg.sender,
            shippingAddress: shippingAddress,
            shipped: false,
            isReceived: false
        });

        emit Purchased(id, msg.sender, msg.value);
    }

    function sellerMarkShipped(uint256 id) external {
        require(id < listings.length, "invalid id");
        Listing storage item = listings[id];
        require(item.seller == msg.sender, "only seller");
        require(item.state == State.Reserved, "must be reserved");

        orders[id].shipped = true;
        emit Shipped(id, msg.sender);
    }

    function buyerConfirmReceived(uint256 id) external {
        require(id < listings.length, "invalid id");
        Listing storage item = listings[id];
        PurchaseInfo storage pi = orders[id];

        require(item.state == State.Reserved, "must be reserved");
        require(pi.buyer == msg.sender, "only buyer");
        require(pi.shipped, "seller not marked shipped yet");
        require(!pi.isReceived, "already confirmed");

        pi.isReceived = true;
        item.state = State.Sold;

        uint256 amountToSeller = _milliEthToWei(item.priceMilliEth);
        item.seller.transfer(amountToSeller);

        emit Received(id, msg.sender, amountToSeller);
    }
}