import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'clinic.dart' show open;
import 'core.dart';
import 'places.dart';
import 'theme.dart';
import 'widgets.dart';
import 'widgets/brand_logo.dart';

const helpNumber = '+263778916187';

class PatientMenu extends ConsumerWidget {
  const PatientMenu({super.key, required this.go});
  final void Function(int) go;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Widget item(IconData icon, String label, VoidCallback tap) => ListTile(
        leading: Icon(icon, color: BrandColors.limeBright),
        title: Text(label, style: const TextStyle(color: BrandColors.card)),
        onTap: tap);
    void tab(int i) {
      Navigator.pop(context);
      go(i);
    }

    return Drawer(
      backgroundColor: BrandColors.black,
      child: SafeArea(
        child: ListView(children: [
          const Padding(
              padding: EdgeInsets.all(20),
              child: MedConnectLogo(size: 64)),
          item(Icons.home_outlined, 'Home', () => tab(0)),
          item(Icons.person_outline, 'My Account', () => tab(4)),
          item(Icons.receipt_long, 'My Orders', () => tab(2)),
          item(Icons.place_outlined, 'Saved Locations',
              () => pickPlace(context)),
          item(Icons.help_outline, 'Help',
              () => open(context, 'Help', const HelpPage())),
          item(Icons.description_outlined, 'Terms and Conditions',
              () => open(context, 'Terms and Conditions', const TermsPage())),
          item(Icons.logout, 'Log out',
              () => ref.read(authProvider.notifier).logout()),
        ]),
      ),
    );
  }
}

class HelpPage extends StatelessWidget {
  const HelpPage({super.key});

  @override
  Widget build(BuildContext context) {
    const faqs = {
      'How do I order medicine?':
          'Add items to your cart in the Pharmacy, then tap Place order. Some medicines need a verified prescription.',
      'What is the delivery code?':
          'A 6-digit code in your order. Give it to the rider only when your medicine arrives.',
      'How do I chat with a doctor?':
          'Book a visit, then open Chats.',
    };
    return ListView(padding: const EdgeInsets.all(16), children: [
      const Card(
          child: ListTile(
              leading: Icon(Icons.emergency, color: BrandColors.orange),
              title: Text('MedConnect is not an emergency service'),
              subtitle: Text(
                  'In an emergency, call emergency services or go to the nearest hospital.'))),
      Card(
          child: ListTile(
              leading: const Icon(Icons.call),
              title: const Text('Call or WhatsApp'),
              subtitle: const Text(helpNumber),
              trailing: const Icon(Icons.copy),
              onTap: () async {
                await Clipboard.setData(
                    const ClipboardData(text: helpNumber));
                if (context.mounted) toast(context, 'Number copied');
              })),
      for (final f in faqs.entries)
        Card(
            child: ExpansionTile(
                title: Text(f.key),
                childrenPadding: const EdgeInsets.all(16),
                children: [Text(f.value)])),
    ]);
  }
}

class TermsPage extends StatelessWidget {
  const TermsPage({super.key});

  @override
  Widget build(BuildContext context) {
    const sections = {
      'DRAFT':
          'This text is a placeholder for testing. It has not been reviewed by a lawyer.',
      'The service':
          'MedConnect connects patients with doctors, pharmacies and delivery riders. It is not an emergency service and the app itself does not give medical advice.',
      'What we collect':
          'Your email, name, saved locations, orders, visits, chat messages and any prescription photos you upload.',
      'Who can see it':
          'The doctor, pharmacy or rider serving you sees what they need for that service. Administrators manage accounts and payments.',
      'Payments':
          'Prices, delivery fees and commission are calculated by MedConnect. Refund terms are still to be written.',
      'Questions':
          'Contact $helpNumber to ask about your data or to request deletion.',
    };
    return ListView(padding: const EdgeInsets.all(16), children: [
      for (final s in sections.entries)
        Card(child: row(s.key, s.value)),
    ]);
  }
}
