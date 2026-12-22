# KosaEdit 0.9.4 (23)

14 października 2026. Zmiany względem 0.9.3 (22).

- **LTC LOCK obok ARM:** przycisk na głównym pasku uruchamia lub kończy Follow LTC. Kolor, kłódka i ON/OFF (WŁ./WYŁ.) pokazują stan trybu. Wyłączenie pozostaje dostępne po zniknięciu karty audio i zachowuje monitoring sygnału. Aktywny tryb nie oznacza poprawnego sygnału: waiting, holdover i relock nadal widać w panelu LTC. Dotychczasowe zasady rozbrojenia/startu/stopu pozostają takie same.
- **Zgoda na wejście LTC:** opóźniona odpowiedź na zgodę macOS sprawdza bieżący projekt, fps, kartę i kanał oraz dostępność wejścia. Zmiana kontekstu odrzuca dawną odpowiedź przed uruchomieniem LTC lub pokazaniem błędu.
- **Potwierdzony status REC:** zapis przełączeń ma osobny wyraźny czerwony przycisk ON i ciemny OFF. Pending / Oczekiwanie oznacza oczekujące potwierdzenie silnika. Przy starcie przycisk pozostaje nieaktywny wizualnie do potwierdzenia, a przy zatrzymaniu zachowuje czerwony stan do potwierdzenia STOP. Kolejny klik odwraca żądaną intencję. Ten REC dotyczy klocków timeline; capture A/V pozostaje osobnym zapisem.
- **Naprawa starszych odczytów:** potwierdzenie konkretnego polecenia REC należy do bieżącego projektu i żądania. Starszy odczyt nie cofa nowego kliknięcia i nie przywraca START po nowszym STOP. Obsłużono szybkie START/STOP/START, przycisk Stop, pauzę, ARM, zmianę utworu/projektu i odrzucony start.
- **Switches status w dwóch kolumnach:** informacje, przyciski połączenia i filtry są obok kafelków M/E Program/Preview oraz AUX. Obie kolumny mają własne przewijanie pionowe; przy wąskim docku dostępne jest przewijanie poziome. Filtry wyświetlania i uprawnienia sterowania/zapisu są zachowane.
- **Chronologiczny import WAV:** po pełnym skanowaniu pliki w podglądzie są uporządkowane według odczytanego TC. Zatwierdzone nowe utwory są dopisywane w kolejności ich ostatecznego początku, także po ręcznej edycji. Równe czasy zachowują kolejność wyboru plików, a nie kolejność zakończenia analizy. Błędne wiersze pozostają widoczne. Dotychczasowej setlisty nie sortuje się ponownie. Jeden Undo, zachowanie pochodzenia LTC i ochrona przed kolizjami pozostają w mocy.
- **Dokumentacja PL/EN:** uaktualniono pełne podręczniki, Companion i historię zmian. Schemat1, Companion0.2.0 / API0.5 / Feedback1 pozostają zgodne.

[Raport testów](TEST_REPORT_0.9.4.md). Testy oprogramowania nie zastępują fizycznego odbioru ATEM/LTC i odsłuchu na rzeczywistym wyjściu.

## English

LTC LOCK now sits beside ARM and shows ON/OFF explicitly. It controls existing LTC follow; input monitoring and signal-validity diagnostics remain separate. Turning follow off retains monitoring, and Stop remains available if the audio device disappears.

The switch-change REC button shows confirmed ON/OFF plus Pending rather than relying on a tint hidden by its inherited button style. Recording command identities prevent old status samples or retired START acknowledgements from overwriting a newer request. Stop, pause, arm, scene/project replacement and rapid toggles are covered. Captured video/audio recording remains separate.

Switcher status places connection/actions/filters beside output tiles, with independent vertical scrolling and horizontal access in narrow docks. Completed LTC WAV previews use decoded timecode order; imported songs use final edited start times, preserving selection-order ties, previous setlist order, source provenance and atomic Undo.
