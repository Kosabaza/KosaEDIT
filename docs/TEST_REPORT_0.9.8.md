# KosaEdit 0.9.8 (30) - listy opisów ujęć

16 października 2026. Wersja poprzednia: 0.9.7 (29).

## Zakres

Projekt zawiera niezależną bibliotekę `shotDescriptionLists` z przypisaniami kamer i pełnymi wielowierszowymi opisami. Wybór kopiuje tekst do `Shot.notes`. Ręczna edycja pozostaje dostępna w pełnym edytorze, małym edytorze timeline, Inspectorze oraz Cue view. Zarządzanie jest dostępne przez Timeline, preferencje Project/Cameras i przyciski przy polu opisu.

Zapis bibliotek ma lokalny draft, walidację kamer i tekstu, kontrolę projektu/sesji/niezmienionych list, jedną pozycję Undo i zapis odzyskiwania. Schemat projektu pozostaje 1; brak lub null nowego pola w starszym pliku oznacza pustą bibliotekę. Późniejsza edycja albo usunięcie wpisu nie zmienia kopii opisu w ujęciach.

Dodano poprawkę CSV dla pojedynczego LF/CR oraz klasyfikacji historii metadanych po zmianie ochrony hasłem. Utrzymano kontrolę aktualnej ochrony, a Undo/Redo opisów i list nie rekonfiguruje zegara, Conductor ani odtwarzacza. To nie są zmiany transportu, zasad LTC, protokołu ATEM ani Companion.

## Wyniki

Logi są w `docs/qa/2026-10-16-shot-descriptions/`.

| Zestaw | Wynik | Dowód |
|---|---:|---|
| Core - cały pakiet | 404 testy, 52 zestawy, 0 błędów | `core/core-tests.log` |
| AppStore - projekt, edycja, zapis, historia i guardy | 339 / 0 | `appstore-final.log` |
| Preferencje natywne PL/EN | 71 / 0 | `preferences-native.log` |
| Nowy manager i pola opisów | 38 / 0 | `ui/fields.log` |
| Nowe menu i edycja opisów Cue | 43 / 0 | `cue/description-cue.log` |
| Zachowane funkcje nazw i inline Cue | 54 / 0 | `cue/title-regression.log`, z ograniczeniem prezentacji opisanym niżej |
| Aktualizowane 4 PDF | 288 kontroli, 191 stron, 0 błędów | `documentation/documentation-qa.json` |

22 nowe funkcje testowe Core obejmują: listy jednej/wielu/wszystkich kamer i listy nieprzypisane; niezależność od nazw ujęć; kolejność i normalizację; CRLF, tabulatory, akapity, Unicode i granice długości; niedozwolone znaki; walidację usuniętej kamery; brakujące/null/błędne metadane; zapis/odczyt/recovery i CSV LF/CR/CRLF.

10 nowych scenariuszy AppStore sprawdza pojedynczy zapis i Undo, brak rekonfiguracji Conductor i mediów przy historii, bieżącą ochronę po zmianie hasła, kopię pełnych notatek, zachowanie tekstu po usunięciu listy, brak zmian po normalizowanym no-op, odrzucanie nieaktualnego projektu/list/sesji/kamery/opisu, ARM i blokadę hasłem oraz otwieranie różnych projektów bez mieszania bibliotek.

Fixture pól używa rzeczywistych widoków i natywnego pola małego edytora z inertnym modelem. Sprawdza także aktywny draft tekstowy, zastąpienie bindingu pełnym wielowierszowym opisem, Enter i Escape. Sam dropdown SwiftUI Menu nie był otwierany na ekranie; sprawdzono pełny tekst trafiający przez jego binding i rzeczywisty natywny edytor. Zrzuty PL/EN managera, pól i blokady obejrzano: bez przycięć. Inspector ma dodatkowo tożsamość edytora obejmującą projekt, sesję, ujęcie i kamerę, aby stary lokalny draft nie przechodził do nowego kontekstu.

Końcowy test Cue używa rzeczywistego Coordinator/AppStore/NSMenu, kontrolek NSAlert i callbacków Save/Cancel. Przechwytuje prezentację sheetów w prywatnym oknie bez wywołania systemowej prezentacji. Końcowe liczniki: seeks=0, shuttle=0, routes=0, ownerVisible=false i childVisible=false. Menu pozostaje stabilne przy 100 aktualizacjach aktywnych wierszy; katalogi są odczytywane podczas otwierania edycji/menu, bez nowej pracy katalogowej przy każdym ticku.

## Ograniczenia i historia kontroli

Początkowy test Cue odziedziczył natywną prezentację `NSAlert.beginSheetModal` z dotychczasowego testu tytułów. AppKit nieoczekiwanie pokazał prywatne okno/sheet testowe; końcowy assert to wykrył i proces testowy został zakończony. Nie sterował mikserem ani użytkową KosaEdit. Końcowa osłona blokuje właściciela i przechwytuje prezentację dziecka; sprawdza callback/accessory integration, nie fizyczne kliknięcie widocznego dialogu. Starsze 54 kontrole tytułów potwierdzają funkcjonalność, ale nie są dowodem niewidocznej prezentacji. Historia i osobny probe osłony pozostają w `cue/README.md` i logach.

Żaden test nie łączył fizycznego ATEM/HyperDeck/audio/capture ani nie uruchamiał lub restartował użytkowej KosaEdit. Używane były prywatne projekty, modelowe adaptory, wydzielone domeny preferencji i prywatny pasteboard. Nie wykonano nowego pomiaru sprzętowego ani benchmarku FPS; optymalizacje z build 29 są zachowane. Testy nie zastępują próby na zestawie realizacyjnym.

Po niezależnym przeglądzie poprawiono normalizowanie `editProtection` podczas rozpoznawania historii metadanych. Osobna regresja dodawania, zmiany i usunięcia rekordu ochrony pomiędzy zapisem listy a Undo/Redo potwierdza zachowanie aktualnego rekordu i odtwarzania. Kompilacja i testy korzystają z `DEVELOPER_DIR=/Library/Developer/CommandLineTools`, bez zmiany globalnego wyboru Xcode i bez akceptowania licencji w imieniu użytkownika.

## Dokumentacja i odbiór

Zaktualizowano Manual PL/EN i Changelog PL/EN dla 0.9.8 (30), w tym prawdziwe zrzuty prywatnego widoku list opisów oraz historię poprawek 27-29. Instrukcje Companion i oba ich PDF pozostają bajtowo niezmienione, ponieważ API 0.5 i moduł 0.2.0 nie zmieniają się. PDF sprawdzono tekstowo, pod względem granic tekstu i wizualnie na zmienionych stronach.

Przy pierwszej próbie użytkowej: utwórz dwie listy dla różnych kamer i listę wspólną, wybierz wielowierszowy opis we wszystkich edytorach, zmień kamerę i sprawdź dostępne listy. Zapisz projekt, otwórz inny i wróć do pierwszego. Sprawdź Undo/Redo oraz zachowanie już przypisanych opisów po usunięciu listy.

## Pakiet

`build/KosaEdit.app`: **0.9.8 (30), arm64, macOS 14+**, Release i lokalny podpis ad hoc zweryfikowane. Wszystkie sekcje kodu/danych odpowiadają zbudowanemu executable. Pakiet ma 1417 zgodnych kluczy EN/PL, sześć PDF (227 stron łącznie), zachowaną ikonę 3D i 394 pliki objęte zamrożeniem źródeł/testów/skryptów/integracji. SHA-256 podpisanego executable: `883a77560f57f433b649011e0946ec1cd4b2eeb457e876bd4a9f9eaa4ad61bb3`. [Weryfikacja pakietu](qa/2026-10-16-shot-descriptions/package-content.json). Gotowego pakietu nie uruchamiano; aktualizacja nie restartuje aplikacji użytkownika.

## English summary

Build 30 adds project-specific camera-assigned description lists and full-text selection/manual notes editing across all shot editors and Cue view. Existing notes remain independent copies. Legacy projects default to an empty catalog. Software checks cover persistence, assignment, document/CAS guards, protection, history and full multiline content; no physical switcher or user application was controlled. Final Cue testing intercepts sheet presentation and verifies real accessory controls/callbacks; initial native-presentation attempts are documented separately. The four updated PL/EN manual/changelog PDFs are rendered and inspected; Companion remains unchanged.
