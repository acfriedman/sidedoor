#import <TargetConditionals.h>

// Left out of device builds, as all of Sidedoor is.
#if TARGET_OS_SIMULATOR || TARGET_OS_OSX

#import "SidedoorCatch.h"

static NSError *SDRErrorFromException(NSException *exception) {
    NSString *reason = exception.reason ?: exception.name;
    return [NSError errorWithDomain:@"SidedoorCatch"
                               code:1
                           userInfo:@{NSLocalizedDescriptionKey : reason}];
}

NSPredicate *SDRParsePredicate(NSString *format, NSError **error) {
    @try {
        return [NSPredicate predicateWithFormat:format argumentArray:@[]];
    } @catch (NSException *exception) {
        if (error) *error = SDRErrorFromException(exception);
        return nil;
    }
}

NSArray<NSManagedObject *> *SDRFetch(NSManagedObjectContext *context, NSFetchRequest *request, NSError **error) {
    @try {
        return [context executeFetchRequest:request error:error];
    } @catch (NSException *exception) {
        if (error) *error = SDRErrorFromException(exception);
        return nil;
    }
}

BOOL SDRMatches(NSPredicate *predicate, NSManagedObject *object, NSError **error) {
    @try {
        return [predicate evaluateWithObject:object];
    } @catch (NSException *exception) {
        if (error) *error = SDRErrorFromException(exception);
        return NO;
    }
}

BOOL SDRSetValue(NSManagedObject *object, id value, NSString *key, NSError **error) {
    @try {
        [object setValue:value forKey:key];
        return YES;
    } @catch (NSException *exception) {
        if (error) *error = SDRErrorFromException(exception);
        return NO;
    }
}

#endif
