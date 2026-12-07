import 'package:flutter/material.dart';

import '../../core/strings/owner_finance_strings.dart';
import '../../core/utils/formatters.dart';
import '../../data/app_repositories.dart';
import '../../models/facility.dart';
import '../../models/owner_finance.dart';
import '../../theme/app_colors.dart';
import '../wallet/transaction_history_screen.dart';
import '../wallet/withdraw_screen.dart';

/// Doanh thu & Ví của Chủ sân như Web Settlement: số dư ví (đổi Điểm ra tiền, lịch sử) và thu nhập trong kỳ 7/30/90 ngày
/// (GET /wallet/owner/earnings). Không có phí đăng tin / phí duy trì (như Web, chốt 04/12/2026).
class OwnerFinanceScreen extends StatefulWidget {
  /// Đồng hồ cho kỳ báo cáo (test truyền giờ cố định).
  final DateTime Function()? now;

  const OwnerFinanceScreen({super.key, this.now});

  @override
  State<OwnerFinanceScreen> createState() => _OwnerFinanceScreenState();
}

class _OwnerFinanceScreenState extends State<OwnerFinanceScreen> {
  static const List<int> _periods = [7, 30, 90];
  int _periodDays = 30;
  List<Facility> _facilities = [];
  OwnerEarnings? _earnings;
  int _balance = 0;
  int _frozen = 0;
  int _pendingWithdrawal = 0;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Chỉ nhận kết quả của lần tải mới nhất (đổi kỳ liên tục).
  int _loadSeq = 0;

  Future<void> _load() async {
    final seq = ++_loadSeq;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final owner = AppRepositories.owner;
      final wallet = AppRepositories.ownerWallet;
      final now = (widget.now ?? DateTime.now)();
      final today = DateTime(now.year, now.month, now.day);
      final facilities = await owner.getMyFacilities();
      final earnings = await owner.getEarnings(from: today.subtract(Duration(days: _periodDays - 1)), to: today);
      final balance = await wallet.getBalance();
      final frozen = await wallet.getFrozenBalance();
      final pending = await wallet.getPendingWithdrawalAmount();
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _facilities = facilities;
        _earnings = earnings;
        _balance = balance;
        _frozen = frozen;
        _pendingWithdrawal = pending;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _loading = false;
        _error = OwnerFinanceStrings.loadError;
      });
    }
  }

  Future<void> _withdraw() async {
    final suspended = _facilities.where((f) => f.isSuspended).map((f) => f.name).toList();
    final blocked = suspended.isNotEmpty ? OwnerFinanceStrings.withdrawSuspended(suspended) : null;
    if (blocked != null) {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text(OwnerFinanceStrings.withdrawBlockedTitle),
          content: Text(blocked),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text(OwnerFinanceStrings.close)),
          ],
        ),
      );
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => WithdrawScreen(wallet: AppRepositories.ownerWallet)),
    );
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0.5,
        iconTheme: const IconThemeData(color: AppColors.textMain),
        title: const Text(
          OwnerFinanceStrings.title,
          style: TextStyle(color: AppColors.textMain, fontWeight: FontWeight.bold, fontSize: 18),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _walletCard(),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerLeft,
              child: SegmentedButton<int>(
                showSelectedIcon: false,
                segments: [for (final p in _periods) ButtonSegment(value: p, label: Text(OwnerFinanceStrings.periodDays(p)))],
                selected: {_periodDays},
                onSelectionChanged: (v) {
                  setState(() => _periodDays = v.first);
                  _load();
                },
              ),
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.only(top: 60),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              Text(_error!, style: const TextStyle(color: AppColors.textSecondary))
            else if (_earnings != null)
              ..._earningsSection(_earnings!),
          ],
        ),
      ),
    );
  }

  Widget _walletCard() => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      gradient: const LinearGradient(colors: [AppColors.primaryGreen, AppColors.darkGreen]),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(OwnerFinanceStrings.walletBalance, style: TextStyle(color: Colors.white70)),
        const SizedBox(height: 4),
        Text(
          Formatters.vnd(_balance),
          style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.bold),
        ),
        Text(
          OwnerFinanceStrings.frozen(Formatters.vnd(_frozen)),
          style: const TextStyle(color: Colors.white70, fontSize: 12),
        ),
        if (_pendingWithdrawal > 0)
          Text(
            OwnerFinanceStrings.pendingWithdrawal(_pendingWithdrawal),
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: _withdraw,
                icon: const Icon(Icons.account_balance, size: 18),
                label: const Text(OwnerFinanceStrings.withdraw),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: AppColors.darkGreen,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => TransactionHistoryScreen(wallet: AppRepositories.ownerWallet)),
                  );
                  _load();
                },
                icon: const Icon(Icons.history, size: 18),
                label: const Text(OwnerFinanceStrings.history),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white70),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
          ],
        ),
      ],
    ),
  );

  List<Widget> _earningsSection(OwnerEarnings e) {
    final days = _periodDays;
    final facilityMax = e.byFacility.fold<int>(1, (m, f) => f.total > m ? f.total : m);
    return [
      _stat(
        OwnerFinanceStrings.pendingBooking,
        e.pendingBookingAmount,
        OwnerFinanceStrings.pendingBookingSub(e.pendingBookings, e.settlementHoldHours),
        const Color(0xFFB45309),
      ),
      const SizedBox(height: 10),
      _stat(OwnerFinanceStrings.netIncome(days), e.netIncome, OwnerFinanceStrings.walkInCash(Formatters.vnd(e.walkInCashRevenue)),
          AppColors.textMain),
      const SizedBox(height: 10),
      _stat(OwnerFinanceStrings.platformFees(days), e.platformFees, OwnerFinanceStrings.withdrawn(Formatters.vnd(e.withdrawn)),
          const Color(0xFF6D28D9)),
      const SizedBox(height: 12),
      _card(
        children: [
          const Text(OwnerFinanceStrings.breakdownTitle, style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.textMain)),
          const Text(OwnerFinanceStrings.breakdownSub, style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          const SizedBox(height: 8),
          _line(OwnerFinanceStrings.bookingEarnings, e.bookingEarnings, hint: OwnerFinanceStrings.bookingEarningsHint),
          _line(OwnerFinanceStrings.cancelFees, e.cancellationFeeEarnings),
          _line(OwnerFinanceStrings.tournamentFees, e.tournamentFeeEarnings),
          _line(OwnerFinanceStrings.prizesPaid, -e.prizesPaid),
          _line(OwnerFinanceStrings.promotionSpending, -e.promotionSpending),
          const Divider(height: 20),
          _line(OwnerFinanceStrings.netTotal, e.netIncome, bold: true, signed: false),
          if (e.prizeFundsHeld > 0) ...[
            const SizedBox(height: 6),
            Text(OwnerFinanceStrings.prizeFundsHeld(Formatters.vnd(e.prizeFundsHeld)),
                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          ],
        ],
      ),
      const SizedBox(height: 12),
      _card(
        children: [
          const Text(OwnerFinanceStrings.byFacilityTitle, style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.textMain)),
          const Text(OwnerFinanceStrings.byFacilitySub, style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          const SizedBox(height: 8),
          if (e.byFacility.isEmpty)
            const Text(OwnerFinanceStrings.noFacilityEarnings, style: TextStyle(color: AppColors.textSecondary)),
          for (final f in e.byFacility) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Text(f.facilityName, style: const TextStyle(fontWeight: FontWeight.w600))),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(Formatters.vnd(f.total),
                      textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
              ],
            ),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: f.total / facilityMax,
                minHeight: 6,
                backgroundColor: AppColors.divider,
                color: AppColors.primaryGreen,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              OwnerFinanceStrings.facilityLine(
                  Formatters.vnd(f.bookingEarnings), Formatters.vnd(f.cancellationFeeEarnings), Formatters.vnd(f.pendingBookingAmount)),
              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    ];
  }

  Widget _stat(String label, int amount, String sub, Color color) => _card(
        children: [
          Text(label, style: const TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(Formatters.vnd(amount), style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: color)),
          Text(sub, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
        ],
      );

  Widget _card({required List<Widget> children}) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AppColors.cardBorder),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
  );

  Widget _line(String label, int amount, {bool bold = false, bool signed = true, String? hint}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: TextStyle(color: bold ? AppColors.textMain : AppColors.textSecondary, fontWeight: bold ? FontWeight.bold : null)),
                  if (hint != null) Text(hint, style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              flex: 2,
              child: Text(
              '${signed && amount > 0 ? '+' : ''}${Formatters.vnd(amount)}',
              style: TextStyle(
                fontWeight: bold ? FontWeight.bold : FontWeight.w600,
                color: amount < 0 ? const Color(0xFFDC2626) : AppColors.textMain,
              ),
              textAlign: TextAlign.end,
            ),
            ),
          ],
        ),
      );
}
