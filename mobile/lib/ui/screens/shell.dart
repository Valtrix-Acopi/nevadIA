import 'package:material_ui/material_ui.dart';

import '../../state/app_state.dart';
import 'adventure_screens.dart';
import 'assistant_screen.dart';
import 'explore_screens.dart';
import 'home_screen.dart';

/// Navegación inferior fija: Inicio · Explorar · Mi aventura · Asistente.
class Shell extends StatelessWidget {
  const Shell({super.key});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Scaffold(
      body: IndexedStack(index: app.tab, children: const [HomeScreen(), ExploreScreen(), AdventureScreen(), AssistantScreen()]),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(border: Border(top: BorderSide(color: Theme.of(context).dividerColor))),
        child: NavigationBar(
          selectedIndex: app.tab,
          onDestinationSelected: (i) => app.update(() => app.tab = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'Inicio'),
            NavigationDestination(icon: Icon(Icons.explore_outlined), selectedIcon: Icon(Icons.explore_rounded), label: 'Explorar'),
            NavigationDestination(icon: Icon(Icons.hiking_outlined), selectedIcon: Icon(Icons.hiking_rounded), label: 'Mi aventura'),
            NavigationDestination(icon: Icon(Icons.auto_awesome_outlined), selectedIcon: Icon(Icons.auto_awesome), label: 'Asistente'),
          ],
        ),
      ),
    );
  }
}
