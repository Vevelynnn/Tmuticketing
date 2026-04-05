import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

class ViolatorProfileScreen extends StatelessWidget {
  final String driversFirstName;
  final String driversLastName;
  final String dlPermitNo;

  const ViolatorProfileScreen({
    super.key,
    required this.driversFirstName,
    required this.driversLastName,
    required this.dlPermitNo,
  });

  @override
  Widget build(BuildContext context) {
    final fullName = '$driversFirstName $driversLastName'.trim();

    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: const Text(
          'Violator Profile',
          style: TextStyle(color: Colors.white),
        ),
        backgroundColor: Colors.green.shade700,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream:
            FirebaseFirestore.instance
                .collection('ordinance_violations')
                .where('dlPermitNo', isEqualTo: dlPermitNo)
                .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }

          final docs = snapshot.data?.docs ?? [];

          // Sort by violationDate descending (latest first)
          docs.sort((a, b) {
            final aDate = (a.data() as Map<String, dynamic>)['violationDate'];
            final bDate = (b.data() as Map<String, dynamic>)['violationDate'];
            if (aDate == null || bDate == null) return 0;
            return bDate.toDate().compareTo(aDate.toDate());
          });

          // Use most recent record for profile info
          final latest =
              docs.isNotEmpty ? docs.first.data() as Map<String, dynamic> : {};

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Profile Card ──────────────────────────
                Card(
                  elevation: 3,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        // Avatar
                        CircleAvatar(
                          radius: 40,
                          backgroundColor: Colors.green.shade700,
                          child: Text(
                            driversFirstName.isNotEmpty
                                ? driversFirstName[0].toUpperCase()
                                : '?',
                            style: const TextStyle(
                              fontSize: 36,
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          fullName,
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),

                        // Violation count badge
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color:
                                docs.length >= 3
                                    ? Colors.red.shade100
                                    : Colors.green.shade100,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            '${docs.length} Violation${docs.length != 1 ? 's' : ''}',
                            style: TextStyle(
                              color:
                                  docs.length >= 3
                                      ? Colors.red.shade800
                                      : Colors.green.shade800,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Divider(),
                        const SizedBox(height: 8),

                        // Personal info rows
                        _infoRow(
                          Icons.badge,
                          'DL/Permit No.',
                          latest['dlPermitNo'] ?? '-',
                        ),
                        _infoRow(
                          Icons.home,
                          'Address',
                          latest['address'] ?? '-',
                        ),
                        _infoRow(
                          Icons.directions_car,
                          'Plate Number',
                          latest['plateNumber'] ?? '-',
                        ),
                        _infoRow(
                          Icons.car_repair,
                          'Vehicle Make',
                          latest['vehicleMake'] ?? '-',
                        ),
                        _infoRow(
                          Icons.car_repair,
                          'Vehicle Model',
                          latest['vehicleModel'] ?? '-',
                        ),
                        _infoRow(
                          Icons.local_shipping,
                          'Vehicle Type',
                          latest['vehicleType'] ?? '-',
                        ),
                        _infoRow(
                          Icons.person_outline,
                          'Owner Name',
                          latest['ownerName'] ?? '-',
                        ),
                        _infoRow(
                          Icons.home_outlined,
                          'Owner Address',
                          latest['ownerAddress'] ?? '-',
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // ── Violation History header ──────────────
                Row(
                  children: [
                    Icon(Icons.history, color: Colors.green.shade700),
                    const SizedBox(width: 8),
                    Text(
                      'Violation History',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.green.shade800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // ── Violation list ────────────────────────
                if (docs.isEmpty)
                  const Center(child: Text('No violation history found.'))
                else
                  ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: docs.length,
                    itemBuilder: (context, index) {
                      final v = docs[index].data() as Map<String, dynamic>;
                      final date =
                          v['violationDate'] != null
                              ? DateFormat.yMMMMd().add_jm().format(
                                v['violationDate'].toDate(),
                              )
                              : 'Unknown date';
                      final violations =
                          (v['violations'] as List<dynamic>?) ?? [];
                      final accidentOccurred = v['accidentOccurred'] == true;
                      final accidentPlace =
                          (v['accidentPlace'] ?? '').toString().trim();
                      final officerName = (v['officerName'] ?? '-').toString();
                      final officerId = (v['officerId'] ?? '-').toString();
                      final crNo = (v['crNo'] ?? '-').toString();
                      final mvrrNo = (v['mvrrNo'] ?? '-').toString();
                      final admitStatus =
                          (v['admittedUnderProtest'] ?? '').toString();

                      // ── NEW: ticket number ──
                      final ticketNo =
                          (v['ticketNumber'] ?? '').toString().trim();

                      // ── NEW: driver signature URL ──
                      final signatureUrl =
                          (v['driverSignature'] ?? '').toString().trim();

                      return Card(
                        margin: const EdgeInsets.only(bottom: 14),
                        elevation: 2,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(
                            color:
                                accidentOccurred
                                    ? Colors.red.shade300
                                    : Colors.green.shade200,
                            width: 1,
                          ),
                        ),
                        child: ExpansionTile(
                          // ── Ticket number badge in leading ──
                          leading: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              CircleAvatar(
                                backgroundColor: Colors.green.shade50,
                                child: Text(
                                  '${index + 1}',
                                  style: TextStyle(
                                    color: Colors.green.shade800,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          title: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  date,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                              // Ticket number badge beside date
                              if (ticketNo.isNotEmpty)
                                Container(
                                  margin: const EdgeInsets.only(left: 6),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.green.shade50,
                                    border: Border.all(
                                      color: Colors.green.shade300,
                                    ),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.confirmation_number_outlined,
                                        size: 11,
                                        color: Colors.green.shade700,
                                      ),
                                      const SizedBox(width: 3),
                                      Text(
                                        'Ticket #$ticketNo',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.green.shade800,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                          subtitle: Text(
                            violations.isNotEmpty
                                ? violations.first.toString()
                                : 'No violations listed',
                            style: TextStyle(
                              color: Colors.grey.shade600,
                              fontSize: 12,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing:
                              accidentOccurred
                                  ? const Icon(
                                    Icons.warning_amber,
                                    color: Colors.red,
                                  )
                                  : const Icon(Icons.expand_more),

                          // ── Expanded details ──────────────
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Divider(),

                                  // Ticket number (larger, inside detail)
                                  if (ticketNo.isNotEmpty) ...[
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.green.shade50,
                                        border: Border.all(
                                          color: Colors.green.shade200,
                                        ),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.confirmation_number_outlined,
                                            size: 16,
                                            color: Colors.green.shade700,
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            'Ticket Number: $ticketNo',
                                            style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 14,
                                              color: Colors.green.shade800,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                  ],

                                  // Officer info
                                  _infoRow(
                                    Icons.person,
                                    'Officer',
                                    officerName,
                                  ),
                                  _infoRow(
                                    Icons.badge_outlined,
                                    'Officer ID',
                                    officerId,
                                  ),
                                  _infoRow(Icons.receipt, 'CR No.', crNo),
                                  _infoRow(
                                    Icons.receipt_long,
                                    'MVRR No.',
                                    mvrrNo,
                                  ),

                                  // Admitted / Under Protest
                                  if (admitStatus.isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.gavel,
                                          size: 16,
                                          color:
                                              admitStatus == 'ADMITTED'
                                                  ? Colors.green.shade700
                                                  : Colors.orange.shade700,
                                        ),
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color:
                                                admitStatus == 'ADMITTED'
                                                    ? Colors.green.shade100
                                                    : Colors.orange.shade100,
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                          ),
                                          child: Text(
                                            admitStatus,
                                            style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 12,
                                              color:
                                                  admitStatus == 'ADMITTED'
                                                      ? Colors.green.shade800
                                                      : Colors.orange.shade800,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],

                                  const SizedBox(height: 10),

                                  // Violations list
                                  Text(
                                    'Violations:',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: Colors.green.shade800,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  ...violations.map(
                                    (viol) => Padding(
                                      padding: const EdgeInsets.only(
                                        left: 8,
                                        bottom: 3,
                                      ),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Icon(
                                            Icons.circle,
                                            size: 8,
                                            color: Colors.green.shade700,
                                          ),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                              viol.toString(),
                                              style: const TextStyle(
                                                fontSize: 13,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),

                                  // Accident badge
                                  if (accidentOccurred) ...[
                                    const SizedBox(height: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.red.shade100,
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.warning_amber,
                                            color: Colors.red.shade700,
                                            size: 16,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            accidentPlace.isNotEmpty
                                                ? 'Accident at $accidentPlace'
                                                : 'Accident Occurred',
                                            style: TextStyle(
                                              color: Colors.red.shade800,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],

                                  // ── Driver Signature ───────────
                                  const SizedBox(height: 14),
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.draw_outlined,
                                        size: 16,
                                        color: Colors.deepPurple.shade400,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        "Driver's Signature",
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13,
                                          color: Colors.deepPurple.shade700,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),

                                  if (signatureUrl.isEmpty)
                                    // No signature on file
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 18,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.grey.shade100,
                                        border: Border.all(
                                          color: Colors.grey.shade300,
                                          style: BorderStyle.solid,
                                        ),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Column(
                                        children: [
                                          Icon(
                                            Icons.image_not_supported_outlined,
                                            color: Colors.grey.shade400,
                                            size: 28,
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            'No signature on file',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: Colors.grey.shade500,
                                            ),
                                          ),
                                        ],
                                      ),
                                    )
                                  else
                                    // Signature image from Firebase Storage
                                    Container(
                                      width: double.infinity,
                                      constraints: const BoxConstraints(
                                        maxHeight: 160,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        border: Border.all(
                                          color: Colors.deepPurple.shade200,
                                          width: 1.5,
                                        ),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(9),
                                        child: Image.network(
                                          signatureUrl,
                                          fit: BoxFit.contain,
                                          loadingBuilder: (ctx, child, prog) {
                                            if (prog == null) return child;
                                            return SizedBox(
                                              height: 80,
                                              child: Center(
                                                child: CircularProgressIndicator(
                                                  value:
                                                      prog.expectedTotalBytes !=
                                                              null
                                                          ? prog.cumulativeBytesLoaded /
                                                              prog.expectedTotalBytes!
                                                          : null,
                                                  strokeWidth: 2,
                                                  color: Colors.deepPurple,
                                                ),
                                              ),
                                            );
                                          },
                                          errorBuilder:
                                              (ctx, err, _) => Container(
                                                height: 80,
                                                alignment: Alignment.center,
                                                child: Column(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment.center,
                                                  children: [
                                                    Icon(
                                                      Icons.broken_image,
                                                      color:
                                                          Colors.grey.shade400,
                                                      size: 28,
                                                    ),
                                                    const SizedBox(height: 4),
                                                    Text(
                                                      'Could not load signature',
                                                      style: TextStyle(
                                                        fontSize: 11,
                                                        color:
                                                            Colors
                                                                .grey
                                                                .shade500,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _infoRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: Colors.green.shade700),
          const SizedBox(width: 8),
          Text(
            '$label: ',
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }
}
