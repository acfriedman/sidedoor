#import <CoreData/CoreData.h>

NS_ASSUME_NONNULL_BEGIN

/// Core Data calls that raise an Objective-C exception on bad input, which would end the app.
/// Each returns the exception's reason as an error instead, with no Swift frame for it to unwind.

/// Parses a predicate that takes no arguments.
FOUNDATION_EXPORT NSPredicate *_Nullable SDRParsePredicate(NSString *format, NSError **error);

/// Runs a fetch, which raises when a predicate or a sort names a key the entity lacks.
FOUNDATION_EXPORT NSArray<NSManagedObject *> *_Nullable SDRFetch(
    NSManagedObjectContext *context, NSFetchRequest *request, NSError **error);

/// Sets a value through the object's own accessor, which raises when the value's type is wrong.
FOUNDATION_EXPORT BOOL SDRSetValue(
    NSManagedObject *object, id _Nullable value, NSString *key, NSError **error);

NS_ASSUME_NONNULL_END
