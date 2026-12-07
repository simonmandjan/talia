import '../manage_imports.dart';
import 'package:http/http.dart' as http;
import '../model/MonerooPaymentModel.dart';

const _supportedPaymentTypes = [PAYMENT_TYPE_MONEROO, PAYMENT_TYPE_SEBPAY, PAYMENT_TYPE_AIRTEL_TCHAD, PAYMENT_TYPE_MOOV_TCHAD];

/// Active gateways this app can actually process for this user.
Future<List<PaymentModel>> getUsablePaymentList() async {
  final value = await getPaymentList();
  final isChadNumber = sharedPref.getString(CONTACT_NUMBER).validate().startsWith('+235');
  return value.data!.where((e) => _supportedPaymentTypes.contains(e.type) && (isChadNumber || (e.type != PAYMENT_TYPE_AIRTEL_TCHAD && e.type != PAYMENT_TYPE_MOOV_TCHAD))).toList();
}

/// Wallet top-up buttons stay hidden when this is false (also on network error).
Future<bool> hasOnlinePayment() => getUsablePaymentList().then((list) => list.isNotEmpty).catchError((e) => false);

class PaymentScreen extends StatefulWidget {
  final num? amount;

  PaymentScreen({this.amount});

  @override
  PaymentScreenState createState() => PaymentScreenState();
}

class PaymentScreenState extends State<PaymentScreen> {
  List<PaymentModel> paymentList = [];
  String? selectedPaymentType, monerooSecretKey;

  @override
  void initState() {
    super.initState();
    paymentListApiCall();
  }

  /// Get Payment Gateway Api Call
  Future<void> paymentListApiCall() async {
    appStore.setLoading(true);
    await getUsablePaymentList().then((value) {
      appStore.setLoading(false);
      paymentList.addAll(value);
      for (final element in paymentList) {
        if (element.type == PAYMENT_TYPE_MONEROO) {
          monerooSecretKey = element.isTest == 1 ? element.testValue!.secretKey : element.liveValue!.secretKey;
        }
      }
      if (paymentList.isNotEmpty) selectedPaymentType = paymentList.first.type;
      setState(() {});
    }).catchError((error) {
      appStore.setLoading(false);
      log('${error.toString()}');
    });
  }

  Future<void> paymentConfirm({num? amount}) async {
    Map req = {
      "user_id": sharedPref.getInt(USER_ID),
      "type": "credit",
      "amount": amount ?? widget.amount,
      "transaction_type": "topup",
      "currency": appStore.currencyName,
    };
    appStore.isLoading = true;
    await saveWallet(req).then((value) {
      appStore.isLoading = false;
      Navigator.pop(context, true);
    }).catchError((error) {
      appStore.isLoading = false;

      log(error.toString());
    });
  }

  /// Moneroo Payment
  void monerooPayment() async {
    appStore.setLoading(true);
    try {
      final fullName = sharedPref.getString(USER_NAME).validate();
      final nameParts = fullName.trim().split(' ');
      final firstName = nameParts.isNotEmpty && nameParts.first.isNotEmpty ? nameParts.first : 'Talia';
      final lastName = nameParts.length > 1 ? nameParts.sublist(1).join(' ') : '-';
      final chargeAmount = widget.amount!.round();

      var response = await http.post(
        Uri.parse('https://api.moneroo.io/v1/payments/initialize'),
        headers: {
          HttpHeaders.authorizationHeader: 'Bearer ${monerooSecretKey.validate()}',
          HttpHeaders.contentTypeHeader: 'application/json',
          HttpHeaders.acceptHeader: 'application/json',
        },
        body: jsonEncode({
          'amount': chargeAmount,
          'currency': appStore.currencyName.toUpperCase(),
          'description': 'Talia Wallet Top-up',
          'return_url': 'https://admin.my-talia.com/moneroo-return',
          'customer': {
            'email': sharedPref.getString(USER_EMAIL),
            'first_name': firstName,
            'last_name': lastName,
            'phone': sharedPref.getString(CONTACT_NUMBER),
          },
          'metadata': {
            'user_id': '${sharedPref.getInt(USER_ID)}',
          },
        }),
      );

      appStore.setLoading(false);

      if (response.statusCode == 200 || response.statusCode == 201) {
        var res = MonerooInitResponse.fromJson(jsonDecode(response.body));
        if (res.checkoutUrl == null || res.id == null) {
          toast(language.transactionFailed);
          return;
        }
        final paymentId = res.id!;
        bool returnedWithSuccess = false;
        await launchScreen(
          context,
          WebViewScreen(
            title: 'Moneroo',
            mInitialUrl: res.checkoutUrl,
            successUrlContains: 'https://admin.my-talia.com/moneroo-return',
            onClick: (msg) {
              if (msg == 'Success') {
                returnedWithSuccess = true;
                monerooVerifyPayment(paymentId, chargeAmount);
              }
            },
          ),
        );
        if (!returnedWithSuccess) {
          await monerooVerifyPayment(paymentId, chargeAmount);
        }
      } else {
        toast(language.transactionFailed);
      }
    } catch (e) {
      appStore.setLoading(false);
      toast(language.transactionFailed, print: true);
      log(e.toString());
    }
  }

  Future<void> monerooVerifyPayment(String paymentId, num chargeAmount) async {
    appStore.setLoading(true);
    try {
      var response = await http.get(
        Uri.parse('https://api.moneroo.io/v1/payments/$paymentId/verify'),
        headers: {
          HttpHeaders.authorizationHeader: 'Bearer ${monerooSecretKey.validate()}',
          HttpHeaders.acceptHeader: 'application/json',
        },
      );

      appStore.setLoading(false);

      if (response.statusCode == 200) {
        var res = MonerooVerifyResponse.fromJson(jsonDecode(response.body));
        if (res.isSuccess) {
          toast(language.transactionSuccessful);
          paymentConfirm(amount: chargeAmount);
        } else if (res.status == 'pending' || res.status == 'initiated') {
          toast(language.paymentStillProcessing);
        } else {
          toast(language.transactionFailed);
        }
      } else {
        toast(language.transactionFailed);
      }
    } catch (e) {
      appStore.setLoading(false);
      toast(language.transactionFailed, print: true);
      log(e.toString());
    }
  }

  @override
  void setState(fn) {
    if (mounted) super.setState(fn);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(language.payment, style: boldTextStyle(color: appTextPrimaryColorWhite)),
      ),
      body: Stack(
        children: [
          SingleChildScrollView(
            padding: EdgeInsets.all(16),
            child: Wrap(
              spacing: 16,
              runSpacing: 16,
              children: paymentList.map((e) {
                return inkWellWidget(
                  onTap: () {
                    selectedPaymentType = e.type;
                    setState(() {});
                  },
                  child: Container(
                    width: (MediaQuery.of(context).size.width - 48) / 2,
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 16),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      //backgroundColor: Colors.white,
                      borderRadius: BorderRadius.circular(defaultRadius),
                      border: Border.all(color: selectedPaymentType == e.type ? primaryColor : dividerColor.withValues(alpha: 0.5)),
                    ),
                    child: Row(
                      children: [
                        Image.network(e.gatewayLogo!, width: 40, height: 40),
                        SizedBox(width: 12),
                        Expanded(
                          child: Text(e.title.validate(), style: primaryTextStyle(), maxLines: 2),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          Observer(builder: (context) {
            if (!appStore.isLoading && paymentList.isEmpty) {
              return emptyWidget();
            }
            return Visibility(
              visible: appStore.isLoading,
              child: loaderWidget(),
            );
          }),
        ],
      ),
      bottomNavigationBar: Padding(
        padding: EdgeInsets.all(16),
        child: Visibility(
          visible: paymentList.isNotEmpty,
          child: AppButtonWidget(
            text: language.pay,
            onTap: () {
              if (selectedPaymentType == PAYMENT_TYPE_MONEROO) {
                monerooPayment();
              } else if (selectedPaymentType == PAYMENT_TYPE_SEBPAY) {
                launchScreen(context, SebPayPaymentScreen(amount: widget.amount));
              } else if (selectedPaymentType == PAYMENT_TYPE_AIRTEL_TCHAD) {
                launchScreen(context, AirtelMoneyPaymentScreen(amount: widget.amount));
              } else if (selectedPaymentType == PAYMENT_TYPE_MOOV_TCHAD) {
                launchScreen(context, MoovMoneyPaymentScreen(amount: widget.amount));
              }
            },
          ),
        ),
      ),
    );
  }
}
