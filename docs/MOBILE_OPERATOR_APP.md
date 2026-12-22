# KosaEdit Operator — propozycja aplikacji iOS / Android

Stan: **projekt rozwiązania, bez wdrożonej aplikacji mobilnej**. Aktualizacja: 16 października 2026.

## Zalecany podział odpowiedzialności

Mac pozostaje źródłem timecodu, kolejki ujęć i stanu miksera oraz wykonuje przełączenia. Aplikacja operatorska łączy się z serwerem KosaEdit przez lokalną sieć Wi-Fi. Internet i usługa chmurowa nie są potrzebne podczas takiej pracy. Utrata telefonu albo Wi-Fi nie zatrzymuje realizacji na Macu.

Proponowany klient we Flutterze pozwala utrzymywać wspólny kod aplikacji na iPhone/iPad i Android. Alternatywa to dwa osobne interfejsy natywne: SwiftUI i Kotlin/Compose. Dla podglądu ujęć, tally i odliczania zalecam wspólnego klienta; samo napisanie aplikacji natywnej nie usunie opóźnień sieci.

Początkowy zakres:

- Parowanie kodem QR, wybór operatora/kamery i ponowne połączenie po przerwie.
- Duży timecode, aktualne i nadchodzące ujęcie, nazwa, opis, wyjście Program/Preview/AUX i pasek odliczania.
- Zachowanie kolejki wszystkich kamer, zgodnie z konfiguracją widoków projektu.
- Markery i opis utworu; układ telefonu i tabletu, język PL/EN, tryb ciemny i utrzymanie ekranu włączonego na życzenie.
- Widoczna informacja o utracie lub zestarzeniu danych. Po przerwie aplikacja nie może pokazywać nieaktualnego tally jako potwierdzonego stanu miksera.
- Opcjonalne potwierdzenie gotowości i wybór alternatywnej kamery dopiero po określeniu uprawnień tych działań.

## Co trzeba przygotować w KosaEdit

Istniejący podgląd WWW i stan JSON są podstawą, ale nie są jeszcze kompletnym protokołem aplikacji mobilnej. Obecny token serwera daje również dostęp do sterowania — nie należy używać go jako docelowego tokenu operatorskiego w kodzie QR.

Przed wdrożeniem klienta trzeba dodać:

1. Rozszerzyć i udokumentować istniejący protokół JSON (obecnie API 0.5): identyfikator sesji i projektu, kolejność komunikatów, klatka, FPS, kierunek/prędkość, znacznik czasu, ujęcia, markery i faktyczny stan wyjść.
2. Oddzielne tokeny tylko do odczytu oraz uprawnienia operatora/kamery sprawdzane po stronie Maca, z możliwością odwołania dostępu. Dla ewentualnych komend: jawne uprawnienia i potwierdzenie wyniku.
3. Kanał aktualizacji, np. WebSocket, z ograniczoną kolejką i odrzucaniem przeterminowanych stanów; pełny stan po ponownym połączeniu. Serwer musi obsługiwać klientów poza wątkiem interfejsu.
4. Odkrywanie serwera w LAN z możliwością ręcznego wpisania adresu i parowaniem QR. Konfigurację dostępu do sieci lokalnej oraz transportu zgodną z iOS i Android.
5. Płynny zegar/odliczanie renderowane lokalnie pomiędzy próbkami serwera. Synchronizację z oszacowaniem różnicy zegarów, ograniczonym podtrzymaniem i korektą po seek/LTC jump. Telefon nie podejmuje samodzielnie decyzji o cięciu.
6. Pomiar opóźnienia, testy rozłączenia, uśpienia, powrotu z tła i obciążenia 10–40 klientów podczas przełączania i zmiany rozmiaru timeline.

## Sprzęt i narzędzia

- Obecny Mac Apple Silicon wystarczy do rozwijania obu klientów.
- Pełne Xcode z SDK iOS; same Command Line Tools używane do obecnego programu macOS nie wystarczą do budowania klienta iOS. Flutter SDK oraz narzędzia Android SDK, zwykle instalowane z Android Studio. [Konfiguracja iOS we Flutterze](https://docs.flutter.dev/platform-integration/ios/setup), [konfiguracja Android](https://docs.flutter.dev/platform-integration/android/setup).
- Co najmniej jeden fizyczny iPhone/iPad i jeden telefon/tablet Android; następnie próby na urządzeniach operatorów, również starszych i o różnych rozmiarach ekranu.
- Stabilny punkt dostępowy Wi-Fi dla ekipy i Mac podłączony przewodowo do sieci realizacji. Sieć musi umożliwiać komunikację telefonów z Maciem; sieć gościnna z izolacją klientów może ją uniemożliwić. Docelową liczbę klientów należy sprawdzić na miejscu.
- Własność kont wydawcy, certyfikatów i kluczy podpisu pozostaje po stronie właściciela aplikacji. Nie przekazujemy haseł w rozmowie.

## Rozprowadzanie

Do pierwszych prób można użyć instalacji deweloperskich. Dla wygodnego udostępniania i aktualizowania aplikacji na iOS proponuję TestFlight, następnie właściwy kanał dystrybucji; Android może rozpocząć od testów wewnętrznych Google Play. Kanał prywatny/publiczny i rodzaj konta ustalamy przed publikacją.

Stan zweryfikowany 16.10.2026:

- Apple Developer Program: **99 USD za rok**, cena w lokalnej walucie może zależeć od regionu. Konto osoby fizycznej lub organizacji; organizacja wymaga m.in. danych podmiotu i zwykle D-U-N-S. [Wymagania Apple](https://developer.apple.com/programs/enroll/).
- Google Play Console: **25 USD jednorazowej opłaty rejestracyjnej**, plus weryfikacja konta. [Wymagania Google](https://support.google.com/googleplay/android-developer/answer/6112435?hl=en).
- Nowe osobiste konta Google Play utworzone po 13.11.2023 wymagają przed dostępem do publicznej produkcji testu zamkniętego z co najmniej **12 testerami przez 14 kolejnych dni**. To nie jest wymaganie rozpoczęcia testów wewnętrznych. [Zasady testowania](https://support.google.com/googleplay/android-developer/answer/14151465?hl=en).

Opłaty sklepowe nie obejmują prac programistycznych, urządzeń testowych ani ewentualnych usług online. Publikacja obejmuje też opis aplikacji, ikony, politykę prywatności, deklaracje danych i wymagane przeglądy platform.

## Kolejność wdrożenia

Najpierw kontrakt protokołu i uprawnienia serwera, następnie klient tylko do odczytu na oba systemy i test jednej kamery, potem pełna kolejka i ustawienia operatorów. Po testach całej ekipy można dodać potwierdzenia/alternatywne ujęcia. Podgląd wideo na telefonach i działanie poza LAN to osobne rozszerzenia: wymagają dodatkowego transportu mediów, pasma i zabezpieczenia połączeń.
