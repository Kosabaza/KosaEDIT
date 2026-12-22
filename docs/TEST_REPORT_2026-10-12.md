# KosaEdit — ponowny test, 12 października 2026

Wynik: **71/71 testów programowych oraz 8/8 sprawdzeń HTTP/OSC zaliczonych**. Zaktualizowana aplikacja release została zbudowana, a `codesign --verify --deep --strict` potwierdził poprawność podpisu ad hoc.

## Środowisko i zakres

- macOS, Apple Silicon, Apple Command Line Tools; projekt SwiftPM.
- Testy interfejsu i sieci przeprowadzono w osobnej aplikacji `build/KosaEdit-QA.app`, z identyfikatorem `pl.kosa.KosaEdit.qa` i osobną kopią odzyskiwania.
- Komendy sterujące w próbie sieciowej działały na wyjściach wirtualnych projektu demo. Serwer QA zatrzymano i aplikację QA zamknięto po próbie.
- Fizyczne przełączenia miksera, odbiór LTC i przechwytywanie obrazu nie zostały potwierdzone.

## Testy programowe

Uruchomienie: `zsh Scripts/test.sh`.

| Zestaw | Wynik | Co sprawdzono |
| --- | --- | --- |
| Swift Testing | 43/43 | Timecode i drop-frame, timeline, walidację i wymianę projektów, zapis próby, syntetyczny LTC, walidację adaptera ATEM, ramkowanie HTTP |
| Conductor | 16/16 | Automatykę, relock i holdover, rollover, przejęcie ręczne, izolację tras, ponowne połączenia i spóźnione odpowiedzi |
| AppStore | 12/12 | Historię zmian, zapis nagranych fragmentów, wybór nowego ujęcia, granice scen i odrzucenie starego callbacku projektu |

Testy Conductor korzystają z atrap sprzętu. Testy AppStore kompilują rzeczywistą klasę z SwiftUI i Combine. Testy dekodera LTC korzystają z syntetycznych próbek audio; nie zastępują próby wejścia SSL.

## Działający serwer HTTP/OSC

Uruchomienie: `python3 Scripts/test-network.py --token TOKEN`, po uruchomieniu serwera w QA. Token nie jest zapisany w raporcie.

1. Uwierzytelniony stan zwraca projekt demo i tryb próby.
2. Stan bez tokenu zwraca HTTP 401.
3. Serwer udostępnia spakowaną stronę operatora.
4. Wybór CAM 4 przez HTTP zmienia wirtualny Program.
5. ARM przez HTTP zmienia stan na Armed.
6. DISARM przez HTTP zmienia stan na Disarmed.
7. Pakiet OSC z tokenem i numerem kamery wybiera CAM 5.
8. Nieznana akcja zwraca HTTP 400.

To próba na localhost. Nie potwierdza działania fizycznego tabletu, urządzenia MIDI, Stream Deck ani konfiguracji Companion. Pobranie HTML nie potwierdza renderowania całego interfejsu przeglądarkowego.

## Kontrola interfejsu

- W symulatorze sprawdzono uzbrojenie, odtwarzanie i ręczne przejęcie sterowania.
- Sprawdzono trzy widoki: kamery, ścieżkę realizacji i listę ujęć oraz wybór ujęcia do inspektora.
- W najnowszej kompilacji zmiana tytułu ujęcia i jedno `⌘Z` przywróciły poprzedni tytuł.
- Śledzenie kursora po przejściu do `01:00:30:00` przesunęło oś czasu do właściwej pozycji.
- Sprawdzono czytelność przycisku ARM/DISARM i wysokość kart aktualnego/następnego ujęcia.
- Sprawdzono podstawowe polskie etykiety, ustawienia oraz okno operatora i filtrowanie kamery. Część komunikatów technicznych i etykiet pozostaje po angielsku.
- Lista wejść audio wykryła SSL 2+ Mk II. Nie podano fizycznego sygnału LTC.

## Poprawki wykonane podczas ponownej próby

- Zapis próby zachowuje powrót CAM 1 → CAM 2 → CAM 1 i wybiera faktycznie dodany fragment. Nagranie zastępuje nakładające się fragmenty tej samej trasy.
- Spóźnione odpowiedzi po rozłączeniu lub zmianie trybu nie przywracają starego połączenia. Rozbrojenie unieważnia niewysłane polecenia.
- Zakończenie starszej komendy nie usuwa blokady nowszej komendy Programu.
- Powtórne zatwierdzenie niezmienionej wartości nie dodaje pustego kroku do historii Undo.
- Ograniczono niepotrzebne odświeżanie interfejsu, poprawiono śledzenie osi czasu i lokalizację podstawowych etykiet.
- Utwardzono parser HTTP i poprawiono odczyt wielopakietowych wiadomości MIDI.

## Próby nadal wymagane

Przed realizacją należy przejść scenariusze z [ACCEPTANCE.md](ACCEPTANCE.md), w szczególności:

- ATEM Constellation 4K: rzeczywiste mapowanie wejść, Program/Preview, M/E/AUX, przejścia, makra, rozłączenie i ponowne połączenie.
- Generator LTC → SSL 2+: właściwy kanał, poziom, format, zanik i powrót sygnału, skoki czasu i rollover.
- Pomiar czasu cięcia na obrazie i kalibracja offsetu; dokładność jednej klatki nie jest jeszcze potwierdzona.
- UltraStudio Recorder 3G: SDI/HDMI, wykrywanie formatu i dłuższy odbiór obrazu.
- Pełna próba koncertowa, rzeczywista sieć operatorów i sterowniki zewnętrzne.
