Feature: Keys for SwiftData models

  SwiftData is Apple's library for keeping an app's data. Its models have an id of their own kind, which can't be
  written as text. Whether a key can be made from a model depends on what the model calls its own identifier.

  Rule: A model works with IdempotencyKey(fromEntity:) if its own identifier is called id

    Scenario: The key of a model whose identifier is called id is that identifier
      Given the Swift file:
        """swift
        import SwiftData

        @Model
        final class Album {
            @Attribute(.unique) var id: String
            init(id: String) { self.id = id }
        }

        print(IdempotencyKey(fromEntity: Album(id: "album-42")))
        """
      When it is run
      Then it prints:
        """
        album-42
        """

    Scenario: A model whose identifier has another name is refused
      Given the Swift file:
        """swift
        import SwiftData

        @Model
        final class Note {
            @Attribute(.unique) var noteId: String
            init(noteId: String) { self.noteId = noteId }
        }

        let key = IdempotencyKey(fromEntity: Note(noteId: "note-7"))
        """
      When it is compiled
      Then it doesn't compile, with these errors:
        | at                                                           | mentions                                                      |
        | let key = IdempotencyKey(fromEntity: Note(noteId: "note-7")) | 'PersistentIdentifier' conform to 'CustomStringConvertible' |

    Scenario: A model whose identifier has another name works once it says which one is its id
      Given the Swift file:
        """swift
        import SwiftData

        @Model
        final class Note: Identifiable {
            @Attribute(.unique) var noteId: String
            typealias ID = String
            var id: String { noteId }
            init(noteId: String) { self.noteId = noteId }
        }

        print(IdempotencyKey(fromEntity: Note(noteId: "note-7")))
        """
      When it is run
      Then it prints:
        """
        note-7
        """
