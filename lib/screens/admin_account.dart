import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class AdminAccountScreen extends StatefulWidget {
  const AdminAccountScreen({super.key});

  @override
  State<AdminAccountScreen> createState() => _AdminAccountScreenState();
}

class _AdminAccountScreenState extends State<AdminAccountScreen> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  final _formKey = GlobalKey<FormState>();

  String _email = '';
  String _password = '';
  String _firstName = '';
  String _lastName = '';
  String _idNumber = '';
  String _role = 'admin';

  bool _loading = false;
  String _errorMessage = '';

  bool _passwordVisible = false;
  bool _confirmPasswordVisible = false;

  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  /// FILTERS
  String _roleFilter = 'all';
  String _statusFilter = 'all';

  bool get _requiresIdNumber => _role == 'traffic enforcer';

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  /// CHECK DUPLICATE ID
  Future<bool> _isIdNumberTaken(String id) async {
    final query =
        await _firestore
            .collection('users')
            .where('idNumber', isEqualTo: id)
            .limit(1)
            .get();

    return query.docs.isNotEmpty;
  }

  /// CREATE ACCOUNT
  Future<void> _createAccount() async {
    if (!_formKey.currentState!.validate()) return;

    _formKey.currentState!.save();

    setState(() {
      _loading = true;
      _errorMessage = '';
    });

    try {
      if (_requiresIdNumber) {
        if (await _isIdNumberTaken(_idNumber)) {
          setState(() {
            _errorMessage = "ID number already used.";
          });
          return;
        }
      }

      final userCredential = await _auth.createUserWithEmailAndPassword(
        email: _email,
        password: _password,
      );

      final fullName = '$_firstName $_lastName'.trim();

      final userData = {
        'email': _email,
        'firstName': _firstName,
        'lastName': _lastName,
        'fullName': fullName,
        'role': _role,
        'isActive': true,
        'created_at': FieldValue.serverTimestamp(),
      };

      if (_requiresIdNumber) {
        userData['idNumber'] = _idNumber;
      }

      await _firestore
          .collection('users')
          .doc(userCredential.user!.uid)
          .set(userData);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Account created successfully"),
            backgroundColor: Colors.green,
          ),
        );

        _formKey.currentState!.reset();

        _passwordController.clear();
        _confirmPasswordController.clear();
      }
    } catch (e) {
      setState(() {
        _errorMessage = e.toString();
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// ADMIN PASSWORD CONFIRMATION
  Future<bool> _reauthenticateAdmin() async {
    final user = _auth.currentUser;

    if (user == null) return false;

    final controller = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,

      builder: (context) {
        return AlertDialog(
          title: const Text("Confirm Password"),

          content: TextField(
            controller: controller,
            obscureText: true,
            decoration: const InputDecoration(labelText: "Admin Password"),
          ),

          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text("Cancel"),
            ),

            ElevatedButton(
              onPressed: () async {
                try {
                  final credential = EmailAuthProvider.credential(
                    email: user.email!,
                    password: controller.text,
                  );

                  await user.reauthenticateWithCredential(credential);

                  Navigator.pop(context, true);
                } catch (_) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text("Incorrect password")),
                  );
                }
              },
              child: const Text("Confirm"),
            ),
          ],
        );
      },
    );

    return confirmed ?? false;
  }

  /// ACTIVATE / DEACTIVATE
  Future<void> _toggleAccountStatus(
    String uid,
    bool currentStatus,
    String name,
  ) async {
    final currentUser = _auth.currentUser;

    if (uid == currentUser?.uid) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("You cannot deactivate your own account")),
      );

      return;
    }

    final confirmed = await _reauthenticateAdmin();

    if (!confirmed) return;

    await _firestore.collection('users').doc(uid).update({
      'isActive': !currentStatus,
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(currentStatus ? "$name deactivated" : "$name activated"),
      ),
    );
  }

  /// DELETE USER
  Future<void> _deleteUser(String uid, String email, String name) async {
    final currentUser = _auth.currentUser;

    if (uid == currentUser?.uid) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Cannot delete your own account")),
      );

      return;
    }

    final confirmed = await _reauthenticateAdmin();

    if (!confirmed) return;

    await _firestore.collection('users').doc(uid).delete();

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text("User deleted")));
  }

  /// USER LIST
  Widget _buildUserList() {
    return StreamBuilder<QuerySnapshot>(
      stream: _firestore.collection('users').snapshots(),

      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final allUsers = snapshot.data!.docs;

        final users =
            allUsers.where((doc) {
              final data = doc.data() as Map<String, dynamic>;

              final role = data['role'] ?? '';
              final isActive = data['isActive'] ?? true;

              if (_roleFilter != 'all' && role != _roleFilter) {
                return false;
              }

              if (_statusFilter == 'active' && !isActive) {
                return false;
              }

              if (_statusFilter == 'inactive' && isActive) {
                return false;
              }

              return true;
            }).toList();

        return ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),

          itemCount: users.length,

          itemBuilder: (context, index) {
            final user = users[index];
            final data = user.data() as Map<String, dynamic>;

            final email = data['email'];
            final name = data['fullName'] ?? email;
            final role = data['role'];
            final idNumber = data['idNumber'] ?? '';

            final isActive = data['isActive'] ?? true;

            final isCurrentUser = user.id == _auth.currentUser?.uid;

            return Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: Colors.blue.shade900,
                  child: Text(
                    name[0].toUpperCase(),
                    style: const TextStyle(color: Colors.white),
                  ),
                ),

                title: Text(name),

                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("$email • Role: $role"),

                    if (idNumber.isNotEmpty) Text("ID No: $idNumber"),

                    Text(
                      isActive ? "Active" : "Deactivated",
                      style: TextStyle(
                        color: isActive ? Colors.green : Colors.red,
                      ),
                    ),
                  ],
                ),

                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: Icon(
                        isActive ? Icons.block : Icons.check_circle,
                        color: isActive ? Colors.orange : Colors.green,
                      ),
                      onPressed:
                          isCurrentUser
                              ? null
                              : () =>
                                  _toggleAccountStatus(user.id, isActive, name),
                    ),

                    if (!isCurrentUser)
                      IconButton(
                        icon: const Icon(Icons.delete, color: Colors.red),
                        onPressed: () => _deleteUser(user.id, email, name),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  /// CREATE FORM
  Widget _buildCreateForm() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),

        child: Form(
          key: _formKey,

          child: Column(
            children: [
              const Text(
                "Create Account",
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),

              const SizedBox(height: 20),

              TextFormField(
                decoration: const InputDecoration(
                  labelText: "First Name",
                  border: OutlineInputBorder(),
                ),
                validator: (v) => v!.isEmpty ? "Enter first name" : null,
                onSaved: (v) => _firstName = v!,
              ),

              const SizedBox(height: 10),

              TextFormField(
                decoration: const InputDecoration(
                  labelText: "Last Name",
                  border: OutlineInputBorder(),
                ),
                validator: (v) => v!.isEmpty ? "Enter last name" : null,
                onSaved: (v) => _lastName = v!,
              ),

              const SizedBox(height: 10),

              TextFormField(
                decoration: const InputDecoration(
                  labelText: "Email",
                  border: OutlineInputBorder(),
                ),
                validator: (v) => !v!.contains("@") ? "Invalid email" : null,
                onSaved: (v) => _email = v!,
              ),

              const SizedBox(height: 10),

              TextFormField(
                controller: _passwordController,
                obscureText: !_passwordVisible,
                decoration: InputDecoration(
                  labelText: "Password",
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _passwordVisible
                          ? Icons.visibility
                          : Icons.visibility_off,
                    ),
                    onPressed: () {
                      setState(() {
                        _passwordVisible = !_passwordVisible;
                      });
                    },
                  ),
                ),
                validator: (v) => v!.length < 6 ? "Min 6 characters" : null,
                onSaved: (v) => _password = v!,
              ),

              const SizedBox(height: 10),

              TextFormField(
                controller: _confirmPasswordController,
                obscureText: !_confirmPasswordVisible,
                decoration: InputDecoration(
                  labelText: "Confirm Password",
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _confirmPasswordVisible
                          ? Icons.visibility
                          : Icons.visibility_off,
                    ),
                    onPressed: () {
                      setState(() {
                        _confirmPasswordVisible = !_confirmPasswordVisible;
                      });
                    },
                  ),
                ),
                validator: (v) {
                  if (v != _passwordController.text) {
                    return "Passwords do not match";
                  }
                  return null;
                },
              ),

              const SizedBox(height: 10),

              DropdownButtonFormField<String>(
                value: _role,

                decoration: const InputDecoration(
                  labelText: "Role",
                  border: OutlineInputBorder(),
                ),

                items: const [
                  DropdownMenuItem(value: 'admin', child: Text("Admin")),

                  DropdownMenuItem(
                    value: 'traffic enforcer',
                    child: Text("Traffic Enforcer"),
                  ),

                  DropdownMenuItem(value: 'encoder', child: Text("Encoder")),
                ],

                onChanged: (v) {
                  setState(() {
                    _role = v!;

                    if (_role != 'traffic enforcer') {
                      _idNumber = '';
                    }
                  });
                },
              ),

              const SizedBox(height: 10),

              if (_requiresIdNumber)
                TextFormField(
                  decoration: const InputDecoration(
                    labelText: "Unique ID Number",
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) => v!.isEmpty ? "Enter ID number" : null,
                  onSaved: (v) => _idNumber = v!,
                ),

              const SizedBox(height: 20),

              ElevatedButton(
                onPressed: _loading ? null : _createAccount,
                child: const Text("Create Account"),
              ),

              if (_errorMessage.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    _errorMessage,
                    style: const TextStyle(color: Colors.red),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Admin Account Manager"),

        backgroundColor: Colors.blue.shade900,

        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),

            onSelected: (value) {
              setState(() {
                if (value == "all_roles") _roleFilter = 'all';
                if (value == "admin") _roleFilter = 'admin';
                if (value == "encoder") _roleFilter = 'encoder';
                if (value == "traffic") _roleFilter = 'traffic enforcer';

                if (value == "all_status") _statusFilter = 'all';
                if (value == "active") _statusFilter = 'active';
                if (value == "inactive") _statusFilter = 'inactive';
              });
            },

            itemBuilder:
                (context) => [
                  const PopupMenuItem(
                    enabled: false,
                    child: Text("Filter Role"),
                  ),

                  const PopupMenuItem(
                    value: "all_roles",
                    child: Text("All Roles"),
                  ),

                  const PopupMenuItem(value: "admin", child: Text("Admin")),

                  const PopupMenuItem(value: "encoder", child: Text("Encoder")),

                  const PopupMenuItem(
                    value: "traffic",
                    child: Text("Traffic Enforcer"),
                  ),

                  const PopupMenuDivider(),

                  const PopupMenuItem(
                    enabled: false,
                    child: Text("Filter Status"),
                  ),

                  const PopupMenuItem(
                    value: "all_status",
                    child: Text("All Accounts"),
                  ),

                  const PopupMenuItem(
                    value: "active",
                    child: Text("Active Accounts"),
                  ),

                  const PopupMenuItem(
                    value: "inactive",
                    child: Text("Deactivated Accounts"),
                  ),
                ],
          ),
        ],
      ),

      body: Padding(
        padding: const EdgeInsets.all(16),

        child: SingleChildScrollView(
          child: Column(
            children: [
              _buildCreateForm(),

              const SizedBox(height: 20),

              const Text(
                "Existing Accounts",
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),

              const SizedBox(height: 10),

              _buildUserList(),
            ],
          ),
        ),
      ),
    );
  }
}
