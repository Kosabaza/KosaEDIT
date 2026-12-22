# KosaEdit 0.9.7 (28) — awaria po Apply / crash after Apply

## Polski

Raport awarii kompilacji 27 wskazał SIGABRT podczas usuwania odtwarzacza podglądu po Apply matched segment. Odłączenie AVPlayerView zmieniało przyciski AVKit i ponownie wchodziło do aktualizowanego grafu fokusu SwiftUI.

Podgląd dopasowania używa teraz AVPlayerLayer w widoku bez fokusu i kontrolek AVKit. Ma własne Play/Pause, suwak pozycji, przewijanie ±5 s i wyciszenie; początkowo jest wyciszony. Jego odłączenie nie publikuje zmian modelu. Zamknięcie sekcji jedynie pauzuje, a Apply wykonuje jeden reset odtwarzacza, kandydata i kontekstu. Ponowne anulowanie już wyczyszczonego podglądu nie publikuje kolejnych zmian. Dopasowanie nadal wymaga podglądu i jawnego Apply; jedno Undo przywraca poprzednie przypisanie.

Weryfikacja obejmuje testy z rzeczywiście zamontowanym podglądem, gotowym AVPlayerItem i wywołaniem Apply w AppStore. Ukryty wariant bazowy nie odtworzył identycznej awarii; podstawą diagnozy pozostaje rzeczywisty raport użytkownika. Szczegóły i ograniczenia zapisano w docs/qa/2026-10-15-v0.9.7-build28.

## English

The build 27 crash report identifies a SIGABRT while dismantling the matching preview after Apply. Detaching AVPlayerView updated AVKit buttons and re-entered SwiftUI's focus graph while it was being invalidated.

The matching preview now uses a nonfocusable AVPlayerLayer surface with SwiftUI Play/Pause, position slider, ±5-second seeking and mute controls. It starts muted. Dismantling the surface publishes no model changes. Dismissing the section only pauses playback; Apply clears the preview, candidate and context once, while repeated cancellation is idempotent. Explicit preview/Apply and single-step Undo remain available.

Regression checks mount the actual preview with a ready AVPlayerItem and invoke AppStore Apply. The unordered baseline window did not reproduce the exact user crash; the production crash stack remains the diagnostic evidence. Full results and limitations are in docs/qa/2026-10-15-v0.9.7-build28.
