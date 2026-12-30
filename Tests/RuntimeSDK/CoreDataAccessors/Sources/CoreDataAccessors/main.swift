// `@NSManaged` properties on hand-written entity classes, on the Objective-C runtime SDK: each
// kind of property is set through its accessor and read back, the objects are saved and fetched
// again in a fresh context, and the object's observers hear the changes. Prints each check and
// stops with a nonzero status when any fails.
import WebCoreData
import WebCombine

final class Person: NSManagedObject, @unchecked Sendable {
    @NSManaged var name: String
    @NSManaged var nickname: String?
    @NSManaged var age: Int64
    @NSManaged var isActive: Bool
    @NSManaged var height: Double
    @NSManaged var born: Date?
    @NSManaged var photo: Data?
    @NSManaged var best: Pet?
    @NSManaged var pets: NSSet?
}

final class Pet: NSManagedObject, @unchecked Sendable {
    @NSManaged var name: String?
    @NSManaged var owner: Person?
    @NSManaged var favouriteOf: Person?
}

nonisolated(unsafe) var failures = 0
func check(_ condition: Bool, _ what: String) {
    print(condition ? "PASS \(what)" : "FAIL \(what)")
    if !condition { failures += 1 }
}

let container = NSPersistentContainer(name: "People", managedObjectModel: _SwiftUIWebCoreDataModel_People.model)
container.persistentStoreDescriptions.first?.url = URL(fileURLWithPath: "/dev/null")
var loadError: (any Error)?
container.loadPersistentStores { _, error in loadError = error }
check(loadError == nil, "the in-memory store loads")

let context = container.viewContext
let person = NSEntityDescription.insertNewObject(forEntityName: "Person", into: context)
check(person is Person, "the entity's objects are the hand-written class")
let pet = NSEntityDescription.insertNewObject(forEntityName: "Pet", into: context) as! Pet
let other = NSEntityDescription.insertNewObject(forEntityName: "Pet", into: context) as! Pet

if let person = person as? Person {
    final class Count: @unchecked Sendable { var value = 0 }
    let heard = Count()
    let observation = person.objectWillChange.sink { heard.value += 1 }

    let born = Date(timeIntervalSinceReferenceDate: 123_456_789)
    let photo = Data([0, 1, 2, 254, 255])
    person.name = "Ada"
    person.nickname = "Countess"
    person.age = 36
    person.isActive = true
    person.height = 1.65
    person.born = born
    person.photo = photo
    pet.name = "Rex"
    other.name = "Tibbles"
    person.best = pet
    person.pets = NSSet(array: [pet, other])

    check(person.name == "Ada", "a String reads back")
    check(person.nickname == "Countess", "an optional String reads back")
    check(person.age == 36, "an Int64 reads back")
    check(person.isActive, "a Bool reads back")
    check(person.height == 1.65, "a Double reads back")
    check(person.born == born, "a Date reads back")
    check(person.photo == photo, "Data reads back")
    check(person.best === pet, "a to-one relationship reads back")
    check(person.pets?.count == 2, "a to-many relationship reads back")
    // Key-value coding sees what the accessors set, and the inverses follow.
    check(person.value(forKey: "age") as? Int == 36, "key-value coding reads what the accessor set")
    check(pet.favouriteOf === person, "the to-one relationship's inverse follows")
    check(other.owner === person, "the to-many relationship's inverse follows")
    check(heard.value >= 9, "the object's observers hear each change (\(heard.value))")

    person.nickname = nil
    check(person.nickname == nil, "an optional String goes back to nil")
    person.isActive = false
    check(!person.isActive, "a Bool goes back to false")
    person.nickname = "Countess"
    person.isActive = true
    _ = observation

    do {
        try context.save()
        check(true, "the context saves")
    } catch {
        check(false, "the context saves (\(error))")
    }

    let fresh = container.newBackgroundContext()
    let request = NSFetchRequest<Person>(entityName: "Person")
    let fetched = (try? fresh.fetch(request)) ?? []
    check(fetched.count == 1, "a fresh context fetches the saved object")
    if let again = fetched.first {
        check(again !== person, "the fresh context's object is its own")
        check(again.name == "Ada" && again.nickname == "Countess", "its strings read back")
        check(again.age == 36 && again.isActive && again.height == 1.65, "its numbers read back")
        check(again.born == born && again.photo == photo, "its date and data read back")
        check(again.best?.name == "Rex", "its to-one relationship reads back")
        let names = Set(((again.pets?.allObjects as? [Pet]) ?? []).compactMap(\.name))
        check(names == ["Rex", "Tibbles"], "its to-many relationship reads back (\(names.sorted()))")
    }
}

if failures > 0 { fatalError("\(failures) check(s) failed") }
print("All checks passed")
