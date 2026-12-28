//
//  CoreDataManager.swift
//  VocabularyForest
//
//  Created by Yakup Kavak on 22.10.2025.
//

import Foundation
import CoreData
import DependencyContainer
import DTO

// MARK: - CORE DATA MANAGER ENUMS

extension CoreDataManager {
    enum ContextType {
        case main
        case background
    }
    enum ImportBookcaseError: Error {
        case alreadyExist
        case missingRequiredFields
    }
}

// MARK: - CORE DATA PROTOCOL

protocol CoreDataManagerProtocol: AnyObject {
    
    // MARK: Properties
    
    var viewContext: NSManagedObjectContext { get }
    var backgroundContext: NSManagedObjectContext { get set }
    
    // MARK: Core Data Operations
    
    func save(in context: NSManagedObjectContext)
    func save(type contextType: CoreDataManager.ContextType)
    func deleteEverything(contextType: CoreDataManager.ContextType)
    func deleteForestData(contextType: CoreDataManager.ContextType)
    
    // MARK: Book Operations
    
    func updateBookAnswer(book: BookModel, type: BattleQuestionType, contextType: CoreDataManager.ContextType) -> Resource<Bool>
    func createSafeBook(learningWord: String, meaningWord: String, exampleSentence: String?, descriptionWord: String?, partOfSpeech: String?, safeBookcase bookcase: BookcaseModel, contextType: CoreDataManager.ContextType) -> BookModel?
    func createBook(learningWord: String, meaningWord: String, exampleSentence: String?, descriptionWord: String?, partOfSpeech: String?, in bookcase: Bookcase, contextType: CoreDataManager.ContextType) -> Book
    func updateBook(bookToUpdate: BookModel, learningWord: String, meaningWord: String, descriptionWord: String?, exampleSentence: String?, onComplete: () -> (), contextType: CoreDataManager.ContextType)
    func deleteBook(book: BookModel, contextType: CoreDataManager.ContextType)
    func fetchBookHelperProperties(book model: BookModel, contextType: CoreDataManager.ContextType) -> BookHelperModel?
    func fetchLimitedSafeBooks(bookCount: Int, memoryType: BookMemoryType ,contextType: CoreDataManager.ContextType) -> [BookModel]?
    func askIsEnoughtLimitedSafeBooks(bookCount: Int, memoryType: BookMemoryType ,contextType: CoreDataManager.ContextType) -> Bool?
    func fetchBooks(model: BookcaseModel, sortDescriptors: [NSSortDescriptor]?, contextType: CoreDataManager.ContextType) -> [BookModel]?
    func fetchSafeBooks(model: BookcaseModel, sortDescriptors: [NSSortDescriptor]?, contextType: CoreDataManager.ContextType) -> [BookModel]?
    func fetchBooks(bookcase: Bookcase, sortDescriptors: [NSSortDescriptor]?, contextType: CoreDataManager.ContextType) -> [BookModel]?
    func fetchAllBooksWithExampleDescription(bookLimit: Int, contextType: CoreDataManager.ContextType) -> [BookModel]?
    func countAllBooks(contextType: CoreDataManager.ContextType) -> Int
    func fetchSafeBooksExampleDescription(model: BookcaseModel, sortDescriptors: [NSSortDescriptor]?, contextType: CoreDataManager.ContextType) -> [BookModel]?
    func fetchSafeBooksExampleDescription(bookcase: Bookcase, sortDescriptors: [NSSortDescriptor]?, contextType: CoreDataManager.ContextType) -> [BookModel]?
    // MARK: Bookcase Operations
    
    func updateBookcase(item: BookcaseDisplayItem, newName: String, learningLang: Language, meaningLang: Language, onComplete: () -> (), contextType: CoreDataManager.ContextType)
    func createBookcase(name: String, learningLanguage: String, meaningLanguage: String, contextType: CoreDataManager.ContextType) -> BookcaseModel?
    func importBookcase(_ request: BookcaseRequest, overwrite: Bool, contextType: CoreDataManager.ContextType, completion: @escaping (Result<Bookcase, CoreDataManager.ImportBookcaseError>) -> Void)
    func deleteBookcase(bookcase model: BookcaseModel, contextType: CoreDataManager.ContextType)
    func deleteBookcase(bookcase: Bookcase, contextType: CoreDataManager.ContextType)
    func fetchSafeBookcases(sortDescriptors: [NSSortDescriptor]?, contextType: CoreDataManager.ContextType) -> [BookcaseModel]?
    func fetchSafeBookcase(book: BookModel, contextType: CoreDataManager.ContextType) -> BookcaseModel?
    func fetchBookcase(name: String, learningLanguageCode: String, meaningLanguageCode: String, contextType: CoreDataManager.ContextType) -> BookcaseModel?
}

class CoreDataManager: CoreDataManagerProtocol {
    
    // MARK: - PROPERTIES
    
    weak var notificationManager: (any NotificationManagerProtocol)?
    let container: NSPersistentContainer
    private let logger: AppLoggerProtocol
    var viewContext: NSManagedObjectContext {
        return container.viewContext
    }
    lazy var backgroundContext: NSManagedObjectContext = {
        let context = container.newBackgroundContext()
        context.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
        context.automaticallyMergesChangesFromParent = true
        return context
    }()
    
    
    // MARK: - INIT
    
    init(inMemory: Bool = false, logger: AppLoggerProtocol = AppLogger.shared) {
        self.logger = logger
        container = NSPersistentContainer(name: "VocabularyForest")
        if inMemory {
            container.persistentStoreDescriptions.first!.url = URL(fileURLWithPath: "/dev/null")
        }
        if let description = container.persistentStoreDescriptions.first {
            description.shouldMigrateStoreAutomatically = true
            description.shouldInferMappingModelAutomatically = true
        }
        
        var loadError: Error?
        container.loadPersistentStores { _, error in
            loadError = error
        }
        
        if let loadError {
            Self.recoverFromStoreLoadFailure(container: container, error: loadError)
        }
        
        viewContext.automaticallyMergesChangesFromParent = true
        backgroundContext.perform { [weak self] in
            guard let self else { return }
            self.checkGame(contextType: .background)
        }
    }
    
    private static func recoverFromStoreLoadFailure(container: NSPersistentContainer, error: Error) {
        assertionFailure("Core Data store couldn't load -> \(error.localizedDescription)")
        
        guard let storeURL = container.persistentStoreDescriptions.first?.url,
              storeURL.isFileURL else {
            fatalError("Core data couldn't init -> \(error.localizedDescription)")
        }
        
        let fileManager = FileManager.default
        let timestamp = Int(Date().timeIntervalSince1970)
        for suffix in ["", "-wal", "-shm"] {
            let source = URL(fileURLWithPath: storeURL.path + suffix)
            guard fileManager.fileExists(atPath: source.path) else { continue }
            let destination = URL(fileURLWithPath: storeURL.path + suffix + ".backup-\(timestamp)")
            try? fileManager.moveItem(at: source, to: destination)
        }
        
        var retryError: Error?
        container.loadPersistentStores { _, error in
            retryError = error
        }
        if let retryError {
            fatalError("Core data couldn't init -> \(retryError.localizedDescription)")
        }
    }
    
    // MARK: - HELPERS
    
    func getContext(for type: ContextType) -> NSManagedObjectContext {
        switch type {
        case .main:
            return viewContext
        case .background:
            return backgroundContext
        }
    }
    
    private func checkGame(contextType: ContextType) {
        let context = getContext(for: contextType)
        context.performAndWait {
            if let allBooks = fetchAllBooks(contextType: contextType) {
                for book in allBooks {
                    if book.longMemory == true {
                        if let oneWeekAgo = Calendar.current.date(byAdding: .day, value: -7, to: Date()) {
                            if let date = book.learningDate, date <= oneWeekAgo {
                                book.longMemory = false
                                book.shortMemory = true
                            }
                        }
                    }
                }
                save(in: context)
            }
        }
    }
    
    func save(in context: NSManagedObjectContext) {
        context.performAndWait {
            guard context.hasChanges else { return }
            do {
                try context.save()
            } catch {
                logger.error("Core Data context save failed: \(error.localizedDescription)", category: .data)
            }
        }
    }
    
    func save(type contextType: ContextType) {
        let context = getContext(for: contextType)
        context.performAndWait {
            guard context.hasChanges else { return }
            do {
                try context.save()
            } catch {
                logger.error("Core Data context save failed: \(error.localizedDescription)", category: .data)
            }
        }
    }
    
    func deleteEverything(contextType: ContextType) {
        batchDelete(entities: CoreDataConstant.entities, contextType: contextType)
    }

    /// Wipes only the account-owned game state; Forest relationships use Nullify rules,
    /// so every forest entity must be deleted explicitly rather than relying on cascade.
    func deleteForestData(contextType: ContextType) {
        batchDelete(entities: CoreDataConstant.forestEntities, contextType: contextType)
    }

    private func batchDelete(entities: [String], contextType: ContextType) {
        let context = getContext(for: contextType)
        context.performAndWait {
            for entity in entities {
                let fetchRequest = NSFetchRequest<NSFetchRequestResult>(entityName: entity)
                let deleteRequest = NSBatchDeleteRequest(fetchRequest: fetchRequest)
                do {
                    try context.execute(deleteRequest)
                } catch {
                    logger.error("Batch delete failed for entity \(entity): \(error.localizedDescription)", category: .data)
                }
            }
            save(in: context)
        }
    }
}

// MARK: - BOOK HELPERS

extension CoreDataManager {
    
    // MARK: - HELPER
    
    func updateBookAnswer(book: BookModel, type: BattleQuestionType, contextType: ContextType) -> Resource<Bool> {
        let context = getContext(for: contextType)
        return context.performAndWait {
            guard let answerBook = fetchSingleBook(book: book, contextType: contextType) else {
                logger.error("updateBookAnswer could not find the book to update", category: .data)
                return .error(error: nil)
            }
            if type == .competitive {
                answerBook.shortMemory = false
                answerBook.longMemory = true
                answerBook.learningDate = Date()
                
            }else if type == .remainder {
                answerBook.learningDate = Date()
            }
            save(type: contextType)
            return .success(true)
        }
    }
    
    // MARK: - CREATE HELPERS
    
    func createSafeBook(learningWord: String,
                    meaningWord: String,
                    exampleSentence: String?,
                    descriptionWord: String?,
                    partOfSpeech: String?,
                    safeBookcase bookcase: BookcaseModel,
                    contextType: ContextType) -> BookModel? {
        let context = getContext(for: contextType)
        return context.performAndWait { () -> BookModel? in
            let book = Book(context: context)
            guard let bookcase = fetchSingleBookcase(bookcase: bookcase, contextType: contextType) else { return nil }
            let uuid = UUID()
            book.id = uuid
            book.learningWord = learningWord
            book.meaningWord = meaningWord
            book.exampleSentence = exampleSentence
            book.descriptionWord = descriptionWord
            book.createdDate = Date()
            book.bookcase = bookcase
            book.partOfSpeech = partOfSpeech
            book.shortMemory = true
            save(in: context)
            Task { @MainActor [weak self]in
                self?.notificationManager?.createNotification(
                    bookId: uuid.uuidString,
                    learningWord: learningWord,
                    meaningWord: meaningWord,
                    description: descriptionWord ?? "",
                    example: exampleSentence ?? ""
                )
            }
            guard let bookId = book.id, let bookcaseId = bookcase.id else { return nil }
            let safeBook = BookModel(id: bookId, bookcaseId: bookcaseId, createdDate: Date(), learningWord: learningWord, meaningWord: meaningWord, longMemory: false, shortMemory: true, partOfSpeech: PartOfSpeech.convertFromCoreData(value: partOfSpeech))
            return safeBook
        }
    }
    
    /// Inserts a book into `bookcase` without saving and without scheduling a reminder;
    /// the caller owns the save. Only `importBookcase` uses this, and a packet is a bulk
    /// insert: saving per word would post one Core Data save notification per word, and
    /// every one of those drives a full bookcase feed refresh. Reminders are skipped for
    /// the same reason -- iOS keeps only 64 pending notification requests, so scheduling
    /// one per packet word just burns main-actor time to have them dropped.
    /// Single-word flows use `createSafeBook`, which still saves and schedules.
    func createBook(learningWord: String,
                    meaningWord: String,
                    exampleSentence: String?,
                    descriptionWord: String?,
                    partOfSpeech: String?,
                    in bookcase: Bookcase,
                    contextType: ContextType) -> Book {
        let context = getContext(for: contextType)
        return context.performAndWait {
            let book = Book(context: context)
            book.id = UUID()
            book.learningWord = learningWord
            book.meaningWord = meaningWord
            book.exampleSentence = exampleSentence
            book.descriptionWord = descriptionWord
            book.createdDate = Date()
            book.bookcase = bookcase
            book.partOfSpeech = partOfSpeech
            book.shortMemory = true
            return book
        }
    }
    
    // MARK: - UPDATE HELPERS
    
    func updateBook(
        bookToUpdate: BookModel,
        learningWord: String,
        meaningWord: String,
        descriptionWord: String?,
        exampleSentence: String?,
        onComplete: () -> (),
        contextType: ContextType
    ) {
        let context = getContext(for: contextType)
        context.performAndWait {
            guard let book = fetchSingleBook(book: bookToUpdate, contextType: contextType) else { return }
            book.learningWord = learningWord
            book.meaningWord = meaningWord
            book.descriptionWord = (descriptionWord?.isEmpty == false) ? descriptionWord : nil
            book.exampleSentence = (exampleSentence?.isEmpty == false) ? exampleSentence : nil
            save(in: context)
        }
    }
    
    // MARK: - DELETE HELPER
    
    func deleteBook(book: BookModel, contextType: ContextType) {
        let context = getContext(for: contextType)
        context.performAndWait {
            if let bookModel = fetchSingleBook(book: book, contextType: contextType) {
                let reminderIDs = reminderIdentifiers(for: bookModel)
                context.delete(bookModel)
                Task { @MainActor [weak self] in
                    self?.notificationManager?.deleteNotifications(bookIds: reminderIDs)
                }
                save(in: context)
            }
        }
    }

    /// Every identifier a book's reminder may have been scheduled under.
    ///
    /// `createSafeBook` keys the request on the book's UUID, but packet imports used to
    /// key it on the object id, so rows from older installs carry that spelling instead.
    /// Removal has to try both or the reminder outlives the word it asks about -- and
    /// since iOS keeps only 64 pending requests, every stray one crowds out a live word.
    private func reminderIdentifiers(for book: Book) -> [String] {
        var identifiers = [book.objectID.uriRepresentation().absoluteString]
        if let id = book.id {
            identifiers.append(id.uuidString)
        }
        return identifiers
    }
    
    // MARK: - FETCH HELPER
    
    func fetchBookHelperProperties(book model: BookModel, contextType: ContextType) -> BookHelperModel? {
        let context = getContext(for: contextType)
        return context.performAndWait {
            let book = fetchSingleBook(book: model, contextType: contextType)
            if let book, let learningCode = book.bookcase?.learningLanguage, let meaningCode = book.bookcase?.meaningLanguage, let bookcaseName = book.bookcase?.name {
                return BookHelperModel(
                    learningcode: learningCode,
                    meaningCode: meaningCode,
                    bookcaseName: bookcaseName
                )
            }else {
                return nil
            }
        }
    }
    
    func fetchLimitedSafeBooks(bookCount: Int, memoryType: BookMemoryType ,contextType: CoreDataManager.ContextType) -> [BookModel]? {
        fetchRandomSafeBooks(
            matching: NSPredicate(format: memoryType == .short ? "shortMemory == YES" : "longMemory == YES"),
            limit: bookCount,
            contextType: contextType
        )
    }

    /// Picks at random because sorting by date would hand every game the same newest words.
    /// Core Data cannot shuffle inside the store, so only the ids of the matching words are
    /// read up front and just the picked rows are loaded.
    private func fetchRandomSafeBooks(matching predicate: NSPredicate, limit: Int, contextType: ContextType) -> [BookModel]? {
        let context = getContext(for: contextType)
        return context.performAndWait {
            let idRequest = NSFetchRequest<NSManagedObjectID>(entityName: CoreDataConstant.bookEntityName)
            idRequest.resultType = .managedObjectIDResultType
            // Early versions deleted a bookcase without its words; those leftovers cannot be asked
            idRequest.predicate = NSCompoundPredicate(
                andPredicateWithSubpredicates: [predicate, NSPredicate(format: "bookcase != nil")]
            )
            do {
                let pickedIDs = Array(try context.fetch(idRequest).shuffled().prefix(limit))
                let request = NSFetchRequest<Book>(entityName: CoreDataConstant.bookEntityName)
                request.predicate = NSPredicate(format: "SELF IN %@", pickedIDs)
                // One damaged record is skipped rather than failing the whole game
                return try context.fetch(request).compactMap { try? $0.safeObject(context: context) }
            } catch {
                logger.error("Random books fetch failed: \(error.localizedDescription)", category: .data)
                return nil
            }
        }
    }
    
    func askIsEnoughtLimitedSafeBooks(bookCount: Int, memoryType: BookMemoryType, contextType: CoreDataManager.ContextType) -> Bool? {
        let context = getContext(for: contextType)
        let isShort = (memoryType == .short)
        
        return context.performAndWait {
            let request = NSFetchRequest<Book>(entityName: CoreDataConstant.bookEntityName)
            if isShort {
                request.predicate = NSPredicate(format: "shortMemory == YES")
            } else {
                request.predicate = NSPredicate(format: "longMemory == YES")
            }
            
            do {
                let count = try context.count(for: request)
                return count >= bookCount
            } catch {
                logger.error("Count fetch failed: \(error.localizedDescription)", category: .data)
                return nil
            }
        }
    }
    
    func fetchBooks(
        model: BookcaseModel,
        sortDescriptors: [NSSortDescriptor]? = nil,
        contextType: ContextType
    ) -> [BookModel]? {
        let context = getContext(for: contextType)
        return context.performAndWait {
            if let bookcase = fetchBookcase(
                name: model.bookcaseName,
                learningLanguageCode: model.learningLanguage,
                meaningLanguageCode: model.meaningLanguage,
                contextType: contextType
            ) {
                let request = NSFetchRequest<Book>(entityName: CoreDataConstant.bookEntityName)
                request.sortDescriptors = sortDescriptors ?? [
                    NSSortDescriptor(keyPath: \Book.createdDate, ascending: false)
                ]
                if let bookcase = fetchSingleBookcase(bookcase: model, contextType: contextType) {
                    request.predicate = NSPredicate(format: "%K == %@", #keyPath(Book.bookcase), bookcase)
                    do {
                        let bookList = try context.fetch(request)
                        let bookModelList = try bookList.map({ try $0.safeObject(context: context) })
                        return bookModelList
                    } catch {
                        logger.error("Books fetch failed: \(error.localizedDescription)", category: .data)
                        return nil
                    }
                }else {
                    return nil
                }
            }else {
                return nil
            }
        }
    }
    
    func fetchSafeBooks(
        model: BookcaseModel,
        sortDescriptors: [NSSortDescriptor]? = nil,
        contextType: ContextType
    ) -> [BookModel]? {
        let context = getContext(for: contextType)
        return context.performAndWait { () -> [BookModel]? in
            let request = NSFetchRequest<Book>(entityName: CoreDataConstant.bookEntityName)
            request.sortDescriptors = sortDescriptors ?? [
                NSSortDescriptor(keyPath: \Book.createdDate, ascending: false)
            ]
            guard let bookcase = fetchSingleBookcase(bookcase: model, contextType: contextType) else { return nil }
            request.predicate = NSPredicate(format: "%K == %@", #keyPath(Book.bookcase) ,bookcase)
            do {
                let bookList = try context.fetch(request)
                let bookModelList = try bookList.map({ try $0.safeObject(context: context) })
                return bookModelList
            } catch {
                logger.error("Books fetch failed: \(error.localizedDescription)", category: .data)
                return nil
            }
        }
    }
    
    func fetchBooks(
        bookcase: Bookcase,
        sortDescriptors: [NSSortDescriptor]? = nil,
        contextType: ContextType
    ) -> [BookModel]? {
        let context = getContext(for: contextType)
        return context.performAndWait {
            let request = NSFetchRequest<Book>(entityName: CoreDataConstant.bookEntityName)
            request.sortDescriptors = sortDescriptors ?? [
                NSSortDescriptor(keyPath: \Book.createdDate, ascending: false)
            ]
            request.predicate = NSPredicate(format: "%K == %@", #keyPath(Book.bookcase), bookcase)
            do {
                let bookList = try context.fetch(request)
                let bookModelList = try bookList.map({ try $0.safeObject(context: context) })
                return bookModelList
            } catch {
                logger.error("Books fetch failed: \(error.localizedDescription)", category: .data)
                return nil
            }
        }
    }
    
    /// The shortMemory filter has to run before the limit: filtering afterwards lets a single
    /// learned word leave the game short of questions.
    func fetchAllBooksWithExampleDescription(bookLimit: Int, contextType: ContextType) -> [BookModel]? {
        fetchRandomSafeBooks(
            matching: NSPredicate(format: "shortMemory == YES AND (exampleSentence != nil OR descriptionWord != nil)"),
            limit: bookLimit,
            contextType: contextType
        )
    }
    
    func fetchSafeBooksExampleDescription(
        model: BookcaseModel,
        sortDescriptors: [NSSortDescriptor]? = nil,
        contextType: ContextType
    ) -> [BookModel]? {
        let context = getContext(for: contextType)
        return context.performAndWait {
            if let bookcase = fetchBookcase(
                name: model.bookcaseName,
                learningLanguageCode: model.learningLanguage,
                meaningLanguageCode: model.meaningLanguage,
                contextType: contextType
            ){
                let request = NSFetchRequest<Book>(entityName: CoreDataConstant.bookEntityName)
                request.sortDescriptors = sortDescriptors ?? [
                    NSSortDescriptor(keyPath: \Book.createdDate, ascending: false)
                ]
                if let bookcase = fetchSingleBookcase(bookcase: model, contextType: contextType) {
                    request.predicate = NSPredicate(
                        format: "%K == %@ AND (exampleSentence != nil OR descriptionWord != nil)",
                        #keyPath(Book.bookcase),
                        bookcase
                    )
                    do {
                        let bookList = try context.fetch(request)
                        let bookModelList = try bookList.map({ try $0.safeObject(context: context) })
                        return bookModelList
                    } catch {
                        logger.error("Books fetch failed: \(error.localizedDescription)", category: .data)
                        return nil
                    }
                }else {
                    return nil
                }
            }
            else {
                return nil
            }
        }
    }
    
    func fetchSafeBooksExampleDescription(
        bookcase: Bookcase,
        sortDescriptors: [NSSortDescriptor]? = nil,
        contextType: ContextType
    ) -> [BookModel]? {
        let context = getContext(for: contextType)
        return context.performAndWait {
            let request = NSFetchRequest<Book>(entityName: CoreDataConstant.bookEntityName)
            request.sortDescriptors = sortDescriptors ?? [
                NSSortDescriptor(keyPath: \Book.createdDate, ascending: false)
            ]
            request.predicate = NSPredicate(
                format: "%K == %@ AND (exampleSentence != nil OR descriptionWord != nil)",
                #keyPath(
                    Book.bookcase
                ) ,
                bookcase
            )
            do {
                let bookList = try context.fetch(request)
                let bookModelList = try bookList.map({ try $0.safeObject(context: context) })
                return bookModelList
            } catch {
                logger.error("Books fetch failed: \(error.localizedDescription)", category: .data)
                return nil
            }
        }
    }

    func countAllBooks(contextType: ContextType) -> Int {
        let context = getContext(for: contextType)
        return context.performAndWait {
            let request = NSFetchRequest<Book>(entityName: CoreDataConstant.bookEntityName)
            return (try? context.count(for: request)) ?? 0
        }
    }
}

// MARK: - BOOKCASE HELPERS

extension CoreDataManager {
    
    // MARK: - UPDATE HELPERS
    
    func updateBookcase(
        item: BookcaseDisplayItem,
        newName: String,
        learningLang: Language,
        meaningLang: Language,
        onComplete: () -> (),
        contextType: ContextType
    ) {
        let context = getContext(for: contextType)
        context.performAndWait {
            guard let bookcase = fetchSingleBookcase(bookcase: item.bookcase, contextType: contextType) else { return }
            bookcase.name = newName
            bookcase.learningLanguage = learningLang.id
            bookcase.meaningLanguage = meaningLang.id
            save(in: context)
        }
    }
    
    // MARK: - CREATE HELPERS
    
    func createBookcase(
        name: String,
        learningLanguage: String,
        meaningLanguage: String,
        contextType: ContextType
    ) -> BookcaseModel? {
        let context = getContext(for: contextType)
        return context.performAndWait {
            let bookcase = Bookcase(context: context)
            bookcase.id = UUID()
            bookcase.name = name
            bookcase.learningLanguage = learningLanguage
            bookcase.meaningLanguage = meaningLanguage
            bookcase.createdDate = Date()
            save(in: context)
            return try? bookcase.safeObject(context: context)
        }
    }
    
    func importBookcase(_ request: BookcaseRequest,
                        overwrite: Bool = true,
                        contextType: ContextType,
                        completion: @escaping (Result<Bookcase, ImportBookcaseError>) -> Void) {
        let context = getContext(for: contextType)
        context.performAndWait {
            do {
                guard
                    let source = request.sourceLanguage,
                    let target = request.targetLanguage,
                    let name = request.name
                else { throw ImportBookcaseError.missingRequiredFields }
                
                let bookcaseName = name
                
                let bookcase: Bookcase
                if let existing = self.fetchBookcase(
                    name: bookcaseName,
                    learningLanguageCode: source,
                    meaningLanguageCode: target,
                    contextType: contextType
                ) {
                    completion(.failure(.alreadyExist))
                    return
                } else {
                    bookcase = Bookcase(context: context)
                    bookcase.id = UUID()
                    bookcase.name = bookcaseName
                    bookcase.createdDate = Date()
                }
                bookcase.learningLanguage = source
                bookcase.meaningLanguage = target
                for word in (request.words ?? []) {
                    _ = self.createBook(
                        learningWord: word.term ?? "",
                        meaningWord: word.definition ?? "",
                        exampleSentence: word.example,
                        descriptionWord: word.description,
                        partOfSpeech: word.partOfSpeech,
                        in: bookcase,
                        contextType: contextType
                    )
                }
                
                self.save(in: context)
                completion(.success(bookcase))
                
            } catch {
                completion(.failure(.missingRequiredFields))
            }
        }
    }
    
    // MARK: - DELETE HELPER
    
    func deleteBookcase(bookcase model: BookcaseModel, contextType: ContextType) {
        let context = getContext(for: contextType)
        context.performAndWait {
            guard let bookcase = fetchSingleBookcase(bookcase: model, contextType: contextType) else { return }
            purge(bookcase, in: context)
        }
    }
    
    func deleteBookcase(bookcase: Bookcase, contextType: ContextType) {
        let context = getContext(for: contextType)
        context.performAndWait {
            purge(bookcase, in: context)
        }
    }

    /// Deletes a bookcase and its books in a single save.
    ///
    /// Each book used to go through `safeObject` and then `deleteBook`, which refetched
    /// it by id and saved the context again -- so clearing a packet-sized bookcase meant
    /// thousands of fetches, thousands of saves, and a full bookcase feed refresh per
    /// word, all on the caller's thread. Deleting straight off the relationship keeps it
    /// to one save and one refresh.
    ///
    /// The books have to be deleted explicitly: the `books` relationship uses the Nullify
    /// delete rule, so dropping only the bookcase would leave every word orphaned. Going
    /// through the objects rather than `safeObject` also means a record with missing
    /// fields is deleted instead of being silently skipped and left behind.
    private func purge(_ bookcase: Bookcase, in context: NSManagedObjectContext) {
        var reminderIDs: [String] = []
        if let books = bookcase.books as? Set<Book> {
            for book in books {
                reminderIDs.append(contentsOf: reminderIdentifiers(for: book))
                context.delete(book)
            }
        }
        context.delete(bookcase)
        save(in: context)
        guard !reminderIDs.isEmpty else { return }
        Task { @MainActor [weak self] in
            self?.notificationManager?.deleteNotifications(bookIds: reminderIDs)
        }
    }
    
    // MARK: - FETCH HELPERS

    func fetchSafeBookcases(
        sortDescriptors: [NSSortDescriptor]? = nil,
        contextType: ContextType
    ) -> [BookcaseModel]? {
        let context = getContext(for: contextType)
        return context.performAndWait {
            let request = NSFetchRequest<Bookcase>(entityName: CoreDataConstant.bookcaseEntityName)
            request.sortDescriptors = sortDescriptors ?? [
                NSSortDescriptor(keyPath: \Bookcase.createdDate, ascending: false)
            ]
            do {
                let list = try context.performAndWait {
                    try context.fetch(request)
                }
                // One record with missing fields must not blank the whole list.
                let bookcases = list.compactMap { try? $0.safeObject(context: context) }
                return bookcases
            } catch {
                return nil
            }
        }
    }
    
    func fetchSafeBookcase(
        book: BookModel,
        contextType: ContextType
    ) -> BookcaseModel? {
        let context = getContext(for: contextType)
        return context.performAndWait {
            let request = NSFetchRequest<Bookcase>(entityName: CoreDataConstant.bookcaseEntityName)
            let bookcaseId = book.bookcaseId
            request.predicate = NSPredicate(format: "id == %@", bookcaseId as CVarArg)
            request.fetchLimit = 1
            do {
                let singleBookcase = try context.performAndWait {
                    try context.fetch(request)
                }
                let safeBookcase = try singleBookcase.first?.safeObject(context: context)
                return safeBookcase
            } catch {
                logger.error("Bookcase fetch failed: \(error.localizedDescription)", category: .data)
                return nil
            }
        }
    }
    
    func fetchBookcase(
        name: String,
        learningLanguageCode: String,
        meaningLanguageCode: String,
        contextType: ContextType
    ) -> BookcaseModel? {
        let context = getContext(for: contextType)
        return context.performAndWait {
            let request = NSFetchRequest<Bookcase>(entityName: CoreDataConstant.bookcaseEntityName)
            request.predicate = NSPredicate(format: "name == %@ AND learningLanguage == %@ AND meaningLanguage == %@", name, learningLanguageCode, meaningLanguageCode)
            request.fetchLimit = 1
            do {
                let bookcases = try context.fetch(request)
                let firtBookcase = bookcases.first
                let bookcase = try firtBookcase?.safeObject(context: context)
                return bookcase
            } catch {
                logger.error("First bookcase fetch failed: \(error.localizedDescription)", category: .data)
                return nil
            }
        }
    }
}

// MARK: - PRIVATE CORE DATA WORKS

private extension CoreDataManager {
    func fetchSingleBook(book: BookModel, contextType: ContextType) -> Book? {
        let context = getContext(for: contextType)
        return context.performAndWait {
            let request = NSFetchRequest<Book>(entityName: CoreDataConstant.bookEntityName)
            request.predicate = NSPredicate(format: "id == %@", book.id as CVarArg)
            request.fetchLimit = 1
            do {
                let booklist = try context.fetch(request)
                return booklist.first
            } catch {
                logger.error("Book could not be fetched by id \(book.id)", category: .data)
                return nil
            }
        }
    }
    
    func fetchSingleBookcase(bookcase: BookcaseModel, contextType: ContextType) -> Bookcase? {
        let context = getContext(for: contextType)
        return context.performAndWait {
            let request = NSFetchRequest<Bookcase>(entityName: CoreDataConstant.bookcaseEntityName)
            request.predicate = NSPredicate(format: "id == %@", bookcase.id as CVarArg)
            request.fetchLimit = 1
            do {
                let booklist = try context.fetch(request)
                return booklist.first
            } catch {
                logger.error("Bookcase could not be fetched by id \(bookcase.id)", category: .data)
                return nil
            }
        }
    }
    
    func fetchAllBooks(
        sortDescriptors: [NSSortDescriptor]? = nil,
        contextType: ContextType
    ) -> [Book]? {
        let context = getContext(for: contextType)
        return context.performAndWait {
            let request = NSFetchRequest<Book>(entityName: CoreDataConstant.bookEntityName)
            request.sortDescriptors = sortDescriptors ?? [
                NSSortDescriptor(keyPath: \Book.createdDate, ascending: false)
            ]
            var results: [Book]?
            context.performAndWait {
                do {
                    results = try context.fetch(request)
                }
                catch {
                    results = nil
                    logger.error("Fetch failed: \(error.localizedDescription)", category: .data)
                }
            }
            return results
        }
    }
}

extension CoreDataManager {
    
    static var preview: CoreDataManager = {
        let manager = CoreDataManager(inMemory: true)
        let context = manager.viewContext
        
        let sampleBookcase = Bookcase(context: context)
        sampleBookcase.name = "Japonca Kelimeler"
        sampleBookcase.createdDate = Date()
        sampleBookcase.learningLanguage = "ja"
        sampleBookcase.meaningLanguage = "tr"
        
        let sampleBook1 = Book(context: context)
        sampleBook1.learningWord = "Konnichiwa"
        sampleBook1.meaningWord = "Merhaba"
        sampleBook1.createdDate = Date().addingTimeInterval(-100)
        sampleBook1.exampleSentence = "Konnichiwa, sensei!"
        sampleBook1.descriptionWord = "Japonca'da 'iyi günler' veya 'merhaba' anlamına gelir."
        sampleBook1.bookcase = sampleBookcase
        
        let sampleBook2 = Book(context: context)
        sampleBook2.learningWord = "Arigatou"
        sampleBook2.meaningWord = "Teşekkürler"
        sampleBook2.createdDate = Date().addingTimeInterval(-200)
        sampleBook2.exampleSentence = "Arigatou gozaimasu."
        sampleBook2.descriptionWord = "Minnettarlık bildiren bir ifade."
        sampleBook2.bookcase = sampleBookcase
        
        let sampleBook3 = Book(context: context)
        sampleBook3.learningWord = "Sayonara"
        sampleBook3.meaningWord = "Güle güle"
        sampleBook3.createdDate = Date().addingTimeInterval(-300)
        sampleBook3.exampleSentence = "Sayonara, mata ashita."
        sampleBook3.descriptionWord = "Ayrılırken kullanılan bir veda sözü."
        sampleBook3.bookcase = sampleBookcase
        
        let sampleBookcase2 = Bookcase(context: context)
        sampleBookcase2.name = "English Basics"
        sampleBookcase2.createdDate = Date().addingTimeInterval(-400)
        sampleBookcase2.learningLanguage = "en"
        sampleBookcase2.meaningLanguage = "tr"
        
        let sampleBook4 = Book(context: context)
        sampleBook4.learningWord = "Apple"
        sampleBook4.meaningWord = "Elma"
        sampleBook4.createdDate = Date().addingTimeInterval(-500)
        sampleBook4.exampleSentence = "An apple a day keeps the doctor away."
        sampleBook4.descriptionWord = "Kırmızı veya yeşil olabilen bir meyve."
        sampleBook4.bookcase = sampleBookcase2
        
        let sampleBook5 = Book(context: context)
        sampleBook5.learningWord = "Code"
        sampleBook5.meaningWord = "Kod"
        sampleBook5.createdDate = Date().addingTimeInterval(-600)
        sampleBook5.exampleSentence = "I need to write some code for my app."
        sampleBook5.descriptionWord = "Bilgisayara talimat vermek için kullanılan komut dizisi."
        sampleBook5.bookcase = sampleBookcase2
        
        let sampleBook6 = Book(context: context)
        sampleBook6.learningWord = "Water"
        sampleBook6.meaningWord = "Su"
        sampleBook6.createdDate = Date().addingTimeInterval(-700)
        sampleBook6.exampleSentence = nil
        sampleBook6.descriptionWord = nil
        sampleBook6.bookcase = sampleBookcase2
        
        manager.save(in: context)
        return manager
    }()
}
