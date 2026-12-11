import '../manage_imports.dart';

class WalletScreen extends StatefulWidget {
  @override
  WalletScreenState createState() => WalletScreenState();
}

class WalletScreenState extends State<WalletScreen> {
  ScrollController scrollController = ScrollController();
  int currentPage = 1;
  int totalPage = 1;

  List<WalletModel> walletData = [];

  num totalAmount = 0;

  UserBankAccount? userBankAccount;

  @override
  void initState() {
    super.initState();
    init();
    scrollController.addListener(() {
      if (scrollController.position.pixels ==
          scrollController.position.maxScrollExtent) {
        if (currentPage < totalPage) {
          appStore.setLoading(true);
          currentPage++;
          setState(() {});

          init();
        }
      }
    });
    afterBuildCreated(() => appStore.setLoading(true));
  }

  void init() async {
    getBankDetail();
    getWalletListApi();
  }

  getWalletListApi() async {
    await getWalletList(page: currentPage).then((value) {
      appStore.setLoading(false);

      currentPage = value.pagination!.currentPage!;
      totalPage = value.pagination!.totalPages!;
      if (value.walletBalance != null)
        totalAmount = value.walletBalance!.totalAmount!;
      if (currentPage == 1) {
        walletData.clear();
      }
      walletData.addAll(value.data ?? []);
      setState(() {});
    }).catchError((error) {
      appStore.setLoading(false);
      log(error.toString());
    });
  }

  getBankDetail() async {
    await getUserDetail(userId: sharedPref.getInt(USER_ID)).then((value) {
      userBankAccount = value.data!.userBankAccount;
      setState(() {});
    }).then((value) {
      log(value);
    });
  }

  @override
  void setState(fn) {
    if (mounted) super.setState(fn);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(language.wallet,
            style: boldTextStyle(color: appTextPrimaryColorWhite)),
      ),
      body: Observer(builder: (context) {
        return Stack(
          children: [
            SingleChildScrollView(
              physics: BouncingScrollPhysics(),
              padding: EdgeInsets.fromLTRB(16, 20, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Align(
                    alignment: Alignment.center,
                    child: Container(
                      padding: EdgeInsets.all(16),
                      margin: EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                          color: primaryColor,
                          borderRadius: BorderRadius.circular(defaultRadius)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(language.availableBalance,
                              style: secondaryTextStyle(color: Colors.white)),
                          SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.max,
                            children: [
                              printAmountWidget(
                                  amount: totalAmount
                                      .toStringAsFixed(digitAfterDecimal),
                                  size: 22,
                                  color: Colors.white),
                            ],
                          )
                        ],
                      ),
                    ),
                  ),
                  Text(language.recentTransactions, style: primaryTextStyle()),
                  AnimationLimiter(
                    child: ListView.builder(
                      padding: EdgeInsets.only(top: 8, bottom: 8),
                      physics: NeverScrollableScrollPhysics(),
                      itemCount: walletData.length,
                      shrinkWrap: true,
                      itemBuilder: (_, index) {
                        WalletModel data = walletData[index];

                        return AnimationConfiguration.staggeredList(
                          delay: Duration(milliseconds: 200),
                          position: index,
                          duration: Duration(milliseconds: 375),
                          child: SlideAnimation(
                            child: Container(
                              margin: EdgeInsets.only(top: 8, bottom: 8),
                              padding: EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                  border: Border.all(
                                      color:
                                          Colors.grey.withValues(alpha: 0.4)),
                                  borderRadius:
                                      BorderRadius.circular(defaultRadius)),
                              child: Row(
                                // crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(
                                            defaultRadius),
                                        color:
                                            Colors.grey.withValues(alpha: 0.2)),
                                    padding: EdgeInsets.all(8),
                                    child: Icon(
                                        data.type == CREDIT
                                            ? Icons.add
                                            : Icons.remove,
                                        color: primaryColor),
                                  ),
                                  SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                            data.type == DEBIT
                                                ? language.moneyDebit
                                                : language.moneyDeposited,
                                            style: boldTextStyle(size: 16)),
                                        SizedBox(height: 4),
                                        Text(printDate(data.createdAt!),
                                            style:
                                                secondaryTextStyle(size: 12)),
                                        Row(
                                          children: [
                                            if (data.description != null && data.description!.isNotEmpty)
                                              Expanded(
                                                child: Text(data.description!,overflow: TextOverflow.ellipsis,
                                                  maxLines: 2,),
                                              )
                                          ],
                                        )
                                      ],
                                    ),
                                  ),
                                  Row(
                                    children: [
                                      Text("${data.type == CREDIT ? "+" : "-"}",
                                          style: boldTextStyle(
                                              color: data.type == CREDIT
                                                  ? Colors.green
                                                  : Colors.red)),
                                      printAmountWidget(
                                          amount:
                                              '${data.amount?.toStringAsFixed(digitAfterDecimal)}',
                                          color: data.type == CREDIT
                                              ? Colors.green
                                              : Colors.red,
                                          weight: FontWeight.bold),

                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  )
                ],
              ),
            ),
            Visibility(
              visible: appStore.isLoading,
              child: loaderWidget(),
            ),
            !appStore.isLoading && walletData.isEmpty
                ? emptyWidget()
                : SizedBox(),
          ],
        );
      }),
      bottomNavigationBar: Padding(
        padding: EdgeInsets.all(16),
        child: Row(
          children: [
            if (totalAmount > 0)
              Expanded(
                child: AppButtonWidget(
                  text: language.withDraw,
                  width: MediaQuery.of(context).size.width,
                  onTap: () async {
                    if (userBankAccount != null &&
                        userBankAccount!.accountNumber.validate().isNotEmpty) {
                      launchScreen(
                          context,
                          WithDrawScreen(
                            bankInfo: userBankAccount!,
                            onTap: () {
                              init();
                            },
                          ));
                    } else {
                      toast(language.missingBankDetail);
                      await launchScreen(context, BankInfoScreen());
                      getBankDetail();
                      // if (res != null) {
                      //   getBankDetail();
                      // }
                    }
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
