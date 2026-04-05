import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class AdminEditVehicle extends StatelessWidget {
  const AdminEditVehicle({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Edit Vehicle Infos")),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            _button(context, "TODA Group", Icons.groups, const TodaPage()),

            const SizedBox(height: 15),

            _button(
              context,
              "Color Coding",
              Icons.palette,
              const ColorCodingPage(),
            ),

            const SizedBox(height: 15),

            _button(context, "Route", Icons.route, const RoutePage()),
          ],
        ),
      ),
    );
  }

  Widget _button(
    BuildContext context,
    String label,
    IconData icon,
    Widget page,
  ) {
    return Material(
      color: Colors.blue.shade800,
      borderRadius: BorderRadius.circular(10),
      elevation: 4,
      child: InkWell(
        onTap: () {
          Navigator.push(context, MaterialPageRoute(builder: (_) => page));
        },
        borderRadius: BorderRadius.circular(10),
        child: Container(
          height: 60,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              Icon(icon, color: Colors.white),
              const SizedBox(width: 15),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const Icon(Icons.arrow_forward_ios, color: Colors.white),
            ],
          ),
        ),
      ),
    );
  }
}

class TodaPage extends StatefulWidget {
  const TodaPage({super.key});

  @override
  State<TodaPage> createState() => _TodaPageState();
}

class _TodaPageState extends State<TodaPage> {
  final controller = TextEditingController();

  Future addToda() async {
    if (controller.text.isEmpty) return;

    await FirebaseFirestore.instance.collection("toda_groups").add({
      "name": controller.text,
    });

    controller.clear();
  }

  Future deleteToda(String id) async {
    final passController = TextEditingController();

    showDialog(
      context: context,
      builder: (_) {
        return AlertDialog(
          title: const Text("Confirm Password"),
          content: TextField(
            controller: passController,
            obscureText: true,
            decoration: const InputDecoration(labelText: "Password"),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text("Cancel"),
            ),

            ElevatedButton(
              onPressed: () async {
                try {
                  final user = FirebaseAuth.instance.currentUser;

                  final cred = EmailAuthProvider.credential(
                    email: user!.email!,
                    password: passController.text,
                  );

                  await user.reauthenticateWithCredential(cred);

                  await FirebaseFirestore.instance
                      .collection("toda_groups")
                      .doc(id)
                      .delete();

                  Navigator.pop(context);
                } catch (e) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text("Wrong password")),
                  );
                }
              },
              child: const Text("Confirm"),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("TODA Groups")),

      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(15),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: controller,
                    decoration: const InputDecoration(
                      labelText: "TODA Group Name",
                    ),
                  ),
                ),

                IconButton(icon: const Icon(Icons.add), onPressed: addToda),
              ],
            ),
          ),

          Expanded(
            child: StreamBuilder(
              stream:
                  FirebaseFirestore.instance
                      .collection("toda_groups")
                      .snapshots(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final docs = snapshot.data!.docs;

                return ListView.builder(
                  itemCount: docs.length,
                  itemBuilder: (context, index) {
                    final data = docs[index];

                    return ListTile(
                      title: Text(data["name"]),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete, color: Colors.red),
                        onPressed: () {
                          deleteToda(data.id);
                        },
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class ColorCodingPage extends StatefulWidget {
  const ColorCodingPage({super.key});

  @override
  State<ColorCodingPage> createState() => _ColorCodingPageState();
}

class _ColorCodingPageState extends State<ColorCodingPage> {
  final controller = TextEditingController();

  Future addColor() async {
    if (controller.text.isEmpty) return;

    await FirebaseFirestore.instance.collection("color_coding").add({
      "name": controller.text,
    });

    controller.clear();
  }

  Future deleteColor(String id) async {
    final passController = TextEditingController();

    showDialog(
      context: context,
      builder: (_) {
        return AlertDialog(
          title: const Text("Confirm Password"),
          content: TextField(
            controller: passController,
            obscureText: true,
            decoration: const InputDecoration(labelText: "Password"),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text("Cancel"),
            ),

            ElevatedButton(
              onPressed: () async {
                try {
                  final user = FirebaseAuth.instance.currentUser;

                  final cred = EmailAuthProvider.credential(
                    email: user!.email!,
                    password: passController.text,
                  );

                  await user.reauthenticateWithCredential(cred);

                  await FirebaseFirestore.instance
                      .collection("color_coding")
                      .doc(id)
                      .delete();

                  Navigator.pop(context);
                } catch (e) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text("Wrong password")),
                  );
                }
              },
              child: const Text("Confirm"),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Color Coding")),

      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(15),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: controller,
                    decoration: const InputDecoration(
                      labelText: "Color Coding",
                    ),
                  ),
                ),

                IconButton(icon: const Icon(Icons.add), onPressed: addColor),
              ],
            ),
          ),

          Expanded(
            child: StreamBuilder(
              stream:
                  FirebaseFirestore.instance
                      .collection("color_coding")
                      .snapshots(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final docs = snapshot.data!.docs;

                return ListView.builder(
                  itemCount: docs.length,
                  itemBuilder: (context, index) {
                    final data = docs[index];

                    return ListTile(
                      title: Text(data["name"]),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete, color: Colors.red),
                        onPressed: () {
                          deleteColor(data.id);
                        },
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class RoutePage extends StatefulWidget {
  const RoutePage({super.key});

  @override
  State<RoutePage> createState() => _RoutePageState();
}

class _RoutePageState extends State<RoutePage> {
  final controller = TextEditingController();

  Future addRoute() async {
    if (controller.text.isEmpty) return;

    await FirebaseFirestore.instance.collection("routes").add({
      "name": controller.text,
    });

    controller.clear();
  }

  Future deleteRoute(String id) async {
    showDialog(
      context: context,
      builder: (_) {
        return AlertDialog(
          title: const Text("Confirm Delete"),
          content: const Text("Are you sure you want to delete this route?"),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text("Cancel"),
            ),

            ElevatedButton(
              onPressed: () async {
                await FirebaseFirestore.instance
                    .collection("routes")
                    .doc(id)
                    .delete();

                Navigator.pop(context);
              },
              child: const Text("Delete"),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Routes")),

      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(15),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: controller,
                    decoration: const InputDecoration(labelText: "Route"),
                  ),
                ),

                IconButton(icon: const Icon(Icons.add), onPressed: addRoute),
              ],
            ),
          ),

          Expanded(
            child: StreamBuilder(
              stream:
                  FirebaseFirestore.instance.collection("routes").snapshots(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final docs = snapshot.data!.docs;

                return ListView.builder(
                  itemCount: docs.length,
                  itemBuilder: (context, index) {
                    final data = docs[index];

                    return ListTile(
                      title: Text(data["name"]),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete, color: Colors.red),
                        onPressed: () {
                          deleteRoute(data.id);
                        },
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
