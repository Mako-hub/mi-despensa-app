import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';
import 'package:mi_despensa_app/widgets/simple_scanner_screen.dart';
import 'package:provider/provider.dart';

/// Unirse a un local con su código de invitación.
void showJoinVenueDialog(BuildContext context, AppConfigProvider appConfig) {
  final codeController = TextEditingController();
  showDialog(
    context: context,
    builder: (dialogCtx) => AlertDialog(
      title: Text(dialogCtx.tr('join_restaurant_title')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: codeController,
            decoration: InputDecoration(
              labelText: dialogCtx.tr('join_token_label'),
              suffixIcon: kIsWeb
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.camera_alt),
                      onPressed: () async {
                        if (!dialogCtx.mounted) return;
                        final result = await Navigator.push(
                          dialogCtx,
                          MaterialPageRoute(
                              builder: (context) =>
                                  const SimpleScannerScreen()),
                        );
                        if (result != null) {
                          codeController.text = result.toString();
                        }
                      },
                    ),
            ),
            textCapitalization: TextCapitalization.characters,
          ),
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: Text(dialogCtx.tr('cancel'))),
        ElevatedButton(
          onPressed: () async {
            if (codeController.text.trim().isNotEmpty) {
              final navigator = Navigator.of(dialogCtx);
              final messenger = ScaffoldMessenger.of(context);
              try {
                await appConfig
                    .joinRestaurantByCode(codeController.text.trim());
                navigator.pop();
              } catch (e) {
                messenger.showSnackBar(SnackBar(content: Text(e.toString())));
              }
            }
          },
          child: Text(dialogCtx.tr('join_btn')),
        ),
      ],
    ),
  ).whenComplete(codeController.dispose);
}

/// Crear un local propio, que queda seleccionado.
void showCreateVenueDialog(BuildContext context, AppConfigProvider appConfig) {
  final nameController = TextEditingController();
  final addressController = TextEditingController();
  bool isCreating = false;
  String? errorMsg;

  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (dialogCtx) => StatefulBuilder(
      builder: (dialogCtx, setLocal) => AlertDialog(
        title: Text(dialogCtx.tr('declare_restaurant_title')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: nameController,
                enabled: !isCreating,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                    labelText: dialogCtx.tr('name_required_label'))),
            const SizedBox(height: 12),
            TextField(
                controller: addressController,
                enabled: !isCreating,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                    labelText: dialogCtx.tr('address_required_label'))),
            if (errorMsg != null) ...[
              const SizedBox(height: 12),
              Text(
                errorMsg!,
                style: TextStyle(
                  color: Theme.of(dialogCtx).colorScheme.error,
                  fontSize: 12.5,
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
              onPressed: isCreating ? null : () => Navigator.pop(dialogCtx),
              child: Text(dialogCtx.tr('cancel'))),
          ElevatedButton(
            onPressed: isCreating
                ? null
                : () async {
                    final name = nameController.text.trim();
                    final address = addressController.text.trim();
                    if (name.isEmpty || address.isEmpty) {
                      setLocal(() =>
                          errorMsg = dialogCtx.trRead('complete_name_address'));
                      return;
                    }
                    setLocal(() {
                      isCreating = true;
                      errorMsg = null;
                    });
                    try {
                      final firestore = Provider.of<FirestoreService>(dialogCtx,
                          listen: false);
                      final currentUser = appConfig.currentUser!;
                      final joinCode =
                          await appConfig.generateGlobalUniqueToken();
                      final newRes = Restaurant(
                        id: FirebaseFirestore.instance
                            .collection('restaurants')
                            .doc()
                            .id,
                        name: name,
                        address: address,
                        assignedUsers: [currentUser.uid],
                        ownerId: currentUser.uid,
                        userRoles: {currentUser.uid: UserRole.owner.toString()},
                        joinCode: joinCode,
                        locationsInitialized: true,
                      );
                      await firestore.createRestaurant(newRes);
                      final updatedUser = AppUser(
                        uid: currentUser.uid,
                        email: currentUser.email,
                        name: currentUser.name,
                        role: currentUser.role,
                        assignedRestaurants: [
                          ...currentUser.assignedRestaurants,
                          newRes.id
                        ],
                      );
                      await appConfig.updateUserProfile(updatedUser);
                      await appConfig.setSelectedRestaurant(newRes);
                      if (dialogCtx.mounted) {
                        Navigator.pop(dialogCtx);
                      }
                    } catch (e) {
                      setLocal(() {
                        isCreating = false;
                        errorMsg =
                            dialogCtx.trRead('create_error', {'error': e});
                      });
                    }
                  },
            child: isCreating
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : Text(dialogCtx.tr('create')),
          ),
        ],
      ),
    ),
  ).whenComplete(() {
    nameController.dispose();
    addressController.dispose();
  });
}
