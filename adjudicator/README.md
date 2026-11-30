# trucebearer-adjudicator

A rules engine, written in plain Ruby, for adjudicating orders in the board game Diplomacy. It has no dependency on Rails. Maps are loaded from data files, and behavior is specified by original test fixtures derived from the DATC scenarios.

The gem is the engine behind [Trucebearer](../README.md). You may depend on it from your own projects under the terms of the AGPL-3.0-or-later (`LICENSE`); see `../TRADEMARKS.md` for how the name may be used.

Status: 0.3.0 holds the classic map, the value objects, order checking, legal orders, and the whole cycle of a game year: adjudication of a movement phase with convoys (convoy paradoxes are settled by Szykman's rule), retreat phases, adjustment phases, and the next phase with the solo victory. The public interface is described in `docs/interface.md`. Where each DATC test case stands is in [docs/datc-compliance.md](docs/datc-compliance.md).
