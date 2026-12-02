        $phpPreludeBody = @"
    protected `$message = '';
    private `$string = '';
    protected `$code = 0;
    protected `$file = '';
    protected `$line = 0;
    private `$trace = [];
    private ?Throwable `$previous = null;
    public function __construct(string `$message = '', int `$code = 0, ?Throwable `$previous = null) {
        if (`$message !== '') { `$this->message = `$message; }
        if (`$code !== 0) { `$this->code = `$code; }
        if (`$previous !== null) { `$this->previous = `$previous; }
    }
    public function getMessage() { return `$this->message; }
    public function getCode() { return `$this->code; }
    public function getPrevious() { return `$this->previous; }
    public function getFile() { return `$this->file; }
    public function getLine() { return `$this->line; }
    public function getTrace() { return `$this->trace; }
    public function getTraceAsString() { return __all_internal_dispatch('Throwable::getTraceAsString', `$this); }
    public function __toString() { return __all_throwable_string(`$this); }
"@
        $phpPreludeSource = "interface Stringable {}`ninterface Throwable extends Stringable {}`n" +
            "class Exception implements Throwable {`n$phpPreludeBody`n}`n" +
            "class Error implements Throwable {`n$phpPreludeBody`n}`n" + @"
class ErrorException extends Exception {
    protected `$severity = 1;
    public function __construct(string `$message = '', int `$code = 0, int `$severity = 1, ?string `$filename = null, ?int `$line = null, ?Throwable `$previous = null) {
        parent::__construct(`$message, `$code, `$previous);
        `$this->severity = `$severity;
        if (`$filename !== null) {
            `$this->file = `$filename;
            if (`$line === null) {
                `$this->line = 0;
            } else {
                `$this->line = `$line;
            }
        } elseif (`$line !== null) {
            `$this->line = `$line;
        }
    }
    public function getSeverity() { return `$this->severity; }
}
class RuntimeException extends Exception {}
class LogicException extends Exception {}
class BadFunctionCallException extends LogicException {}
class BadMethodCallException extends BadFunctionCallException {}
class DomainException extends LogicException {}
class InvalidArgumentException extends LogicException {}
class LengthException extends LogicException {}
class OutOfRangeException extends LogicException {}
class OutOfBoundsException extends RuntimeException {}
class OverflowException extends RuntimeException {}
class RangeException extends RuntimeException {}
class UnderflowException extends RuntimeException {}
class UnexpectedValueException extends RuntimeException {}
class JsonException extends Exception {}
class ClosedGeneratorException extends Exception {}
class CompileError extends Error {}
class ParseError extends CompileError {}
class TypeError extends Error {}
class ArgumentCountError extends TypeError {}
class ValueError extends Error {}
class ArithmeticError extends Error {}
class DivisionByZeroError extends ArithmeticError {}
class AssertionError extends Error {}
class UnhandledMatchError extends Error {}
"@ + @'
interface Traversable {}
interface Iterator extends Traversable {
    public function current();
    public function key();
    public function next();
    public function rewind();
    public function valid();
}
interface OuterIterator extends Iterator {
    public function getInnerIterator(): ?Iterator;
}
interface RecursiveIterator extends Iterator {
    public function hasChildren(): bool;
    public function getChildren(): ?RecursiveIterator;
}
interface IteratorAggregate extends Traversable {
    public function getIterator();
}
interface Countable {
    public function count(): int;
}
interface JsonSerializable {
    public function jsonSerialize(): mixed;
}
interface ArrayAccess {
    public function offsetExists(mixed $offset): bool;
    public function offsetGet(mixed $offset): mixed;
    public function offsetSet(mixed $offset, mixed $value): void;
    public function offsetUnset(mixed $offset): void;
}
interface Serializable {
    public function serialize();
    public function unserialize(string $data);
}
#[AllowDynamicProperties]
class __PHP_Incomplete_Class {}
#[Attribute(1)]
final class Attribute {
    public const TARGET_CLASS = 1;
    public const TARGET_FUNCTION = 2;
    public const TARGET_METHOD = 4;
    public const TARGET_PROPERTY = 8;
    public const TARGET_CLASS_CONSTANT = 16;
    public const TARGET_PARAMETER = 32;
    public const TARGET_CONSTANT = 64;
    public const TARGET_ALL = 127;
    public const IS_REPEATABLE = 128;
    public int $flags;
    public function __construct(int $flags = 127) {
        $this->flags = $flags;
    }
}
#[Attribute(Attribute::TARGET_PARAMETER)]
final class SensitiveParameter {
    public function __construct() {}
}
final class SensitiveParameterValue {
    private readonly mixed $value;
    public function __construct(mixed $value) {
        $this->value = $value;
    }
    public function getValue(): mixed {
        return $this->value;
    }
    public function __debugInfo(): array {
        return [];
    }
}
final class Generator implements Iterator {
    public function current() { return __all_internal_dispatch('Generator::current', $this); }
    public function key() { return __all_internal_dispatch('Generator::key', $this); }
    public function next() { return __all_internal_dispatch('Generator::next', $this); }
    public function rewind() { return __all_internal_dispatch('Generator::rewind', $this); }
    public function valid() { return __all_internal_dispatch('Generator::valid', $this); }
    public function send($value) { return __all_internal_dispatch('Generator::send', $this, $value); }
    public function throw(Throwable $exception) { return __all_internal_dispatch('Generator::throw', $this, $exception); }
    public function getReturn() { return __all_internal_dispatch('Generator::getReturn', $this); }
}
class ReflectionException extends Exception {}
class ReflectionType {
    public function allowsNull() { return __all_internal_dispatch('ReflectionNamedType::allowsNull', $this); }
    public function __toString() { return __all_internal_dispatch('ReflectionNamedType::__toString', $this); }
}
class ReflectionNamedType extends ReflectionType {
    public function getName() { return __all_internal_dispatch('ReflectionNamedType::getName', $this); }
    public function isBuiltin() { return __all_internal_dispatch('ReflectionNamedType::isBuiltin', $this); }
}
class ReflectionUnionType extends ReflectionType {
    public function getTypes(): array { return __all_internal_dispatch('ReflectionCompositeType::getTypes', $this); }
}
class ReflectionIntersectionType extends ReflectionType {
    public function getTypes(): array { return __all_internal_dispatch('ReflectionCompositeType::getTypes', $this); }
}
class ReflectionAttribute {
    public const IS_INSTANCEOF = 2;
    public string $name = '';
    public function getName(): string { return __all_internal_dispatch('ReflectionAttribute::getName', $this); }
    public function getTarget(): int { return __all_internal_dispatch('ReflectionAttribute::getTarget', $this); }
    public function isRepeated(): bool { return __all_internal_dispatch('ReflectionAttribute::isRepeated', $this); }
    public function getArguments(): array { return __all_internal_dispatch('ReflectionAttribute::getArguments', $this); }
    public function newInstance(): object { return __all_internal_dispatch('ReflectionAttribute::newInstance', $this); }
    public function __toString(): string { return __all_internal_dispatch('ReflectionAttribute::__toString', $this); }
}
class ReflectionParameter {
    public string $name = '';
    public function __construct($function, $param) { __all_internal_dispatch('ReflectionParameter::__construct', $this, $function, $param); }
    public function getName() { return __all_internal_dispatch('ReflectionParameter::getName', $this); }
    public function getPosition() { return __all_internal_dispatch('ReflectionParameter::getPosition', $this); }
    public function hasType() { return __all_internal_dispatch('ReflectionParameter::hasType', $this); }
    public function getType() { return __all_internal_dispatch('ReflectionParameter::getType', $this); }
    public function allowsNull() { return __all_internal_dispatch('ReflectionParameter::allowsNull', $this); }
    public function isOptional() { return __all_internal_dispatch('ReflectionParameter::isOptional', $this); }
    public function isDefaultValueAvailable() { return __all_internal_dispatch('ReflectionParameter::isDefaultValueAvailable', $this); }
    public function getDefaultValue() { return __all_internal_dispatch('ReflectionParameter::getDefaultValue', $this); }
    public function isPassedByReference() { return __all_internal_dispatch('ReflectionParameter::isPassedByReference', $this); }
    public function isVariadic() { return __all_internal_dispatch('ReflectionParameter::isVariadic', $this); }
    public function isPromoted() { return __all_internal_dispatch('ReflectionParameter::isPromoted', $this); }
    public function getClass(): ?ReflectionClass { return __all_internal_dispatch('ReflectionParameter::getClass', $this); }
    public function isCallable(): bool { return __all_internal_dispatch('ReflectionParameter::isCallable', $this); }
    public function getAttributes($name = null, int $flags = 0) { return __all_internal_dispatch('ReflectionParameter::getAttributes', $this, $name, $flags); }
    public function __toString(): string { return __all_internal_dispatch('ReflectionParameter::__toString', $this); }
}
class ReflectionProperty {
    public string $name = '';
    public string $class = '';
    public function __construct(object|string $class, string $property) { __all_internal_dispatch('ReflectionProperty::__construct', $this, $class, $property); }
    public function getName() { return $this->name; }
    public function getDeclaringClass() { return __all_internal_dispatch('ReflectionProperty::getDeclaringClass', $this); }
    public function isPublic() { return __all_internal_dispatch('ReflectionProperty::isPublic', $this); }
    public function isProtected() { return __all_internal_dispatch('ReflectionProperty::isProtected', $this); }
    public function isPrivate() { return __all_internal_dispatch('ReflectionProperty::isPrivate', $this); }
    public function isStatic() { return __all_internal_dispatch('ReflectionProperty::isStatic', $this); }
    public function isReadOnly() { return __all_internal_dispatch('ReflectionProperty::isReadOnly', $this); }
    public function isPromoted() { return __all_internal_dispatch('ReflectionProperty::isPromoted', $this); }
    public function isDynamic(): bool { return __all_internal_dispatch('ReflectionProperty::isDynamic', $this); }
    public function isVirtual(): bool { return __all_internal_dispatch('ReflectionProperty::isVirtual', $this); }
    public function isAbstract(): bool { return __all_internal_dispatch('ReflectionProperty::isAbstract', $this); }
    public function isFinal(): bool { return __all_internal_dispatch('ReflectionProperty::isFinal', $this); }
    public function hasHooks(): bool { return __all_internal_dispatch('ReflectionProperty::hasHooks', $this); }
    public function hasHook(PropertyHookType $type): bool { return __all_internal_dispatch('ReflectionProperty::hasHook', $this, $type); }
    public function getHooks(): array { return __all_internal_dispatch('ReflectionProperty::getHooks', $this); }
    public function getHook(PropertyHookType $type): ?ReflectionMethod { return __all_internal_dispatch('ReflectionProperty::getHook', $this, $type); }
    public function getSettableType(): ?ReflectionType { return __all_internal_dispatch('ReflectionProperty::getSettableType', $this); }
    public function getRawValue(object $object): mixed { return __all_internal_dispatch('ReflectionProperty::getRawValue', $this, $object); }
    public function hasType() { return __all_internal_dispatch('ReflectionProperty::hasType', $this); }
    public function getType() { return __all_internal_dispatch('ReflectionProperty::getType', $this); }
    public function hasDefaultValue() { return __all_internal_dispatch('ReflectionProperty::hasDefaultValue', $this); }
    public function getDefaultValue() { return __all_internal_dispatch('ReflectionProperty::getDefaultValue', $this); }
    public function isInitialized(?object $object = null): bool { return __all_internal_dispatch('ReflectionProperty::isInitialized', $this, $object); }
    public function getValue(?object $object = null): mixed { return __all_internal_dispatch('ReflectionProperty::getValue', $this, $object); }
    public function setValue(mixed $objectOrValue, mixed $value = null): void { __all_internal_dispatch('ReflectionProperty::setValue', $this, $objectOrValue, $value); }
    public function setRawValueWithoutLazyInitialization(object $object, mixed $value): void { __all_internal_dispatch('ReflectionProperty::setRawValueWithoutLazyInitialization', $this, $object, $value); }
    public function skipLazyInitialization(object $object): void { __all_internal_dispatch('ReflectionProperty::skipLazyInitialization', $this, $object); }
    public function isLazy(object $object): bool { return __all_internal_dispatch('ReflectionProperty::isLazy', $this, $object); }
    public function getDocComment(): string|false { return __all_internal_dispatch('ReflectionProperty::getDocComment', $this); }
    public function getAttributes(?string $name = null, int $flags = 0) { return __all_internal_dispatch('ReflectionProperty::getAttributes', $this, $name, $flags); }
    public function __toString(): string { return __all_internal_dispatch('ReflectionProperty::__toString', $this); }
}
class ReflectionFunction {
    public string $name = '';
    public function __construct($function) { __all_internal_dispatch('ReflectionFunction::__construct', $this, $function); }
    public function getName() { return $this->name; }
    public function getShortName(): string { return __all_internal_dispatch('ReflectionFunction::getShortName', $this); }
    public function getNamespaceName(): string { return __all_internal_dispatch('ReflectionFunction::getNamespaceName', $this); }
    public function inNamespace(): bool { return __all_internal_dispatch('ReflectionFunction::inNamespace', $this); }
    public function getClosure(): Closure { return __all_internal_dispatch('ReflectionFunction::getClosure', $this); }
    public function isClosure() { return __all_internal_dispatch('ReflectionFunction::isClosure', $this); }
    public function isGenerator() { return __all_internal_dispatch('ReflectionFunction::isGenerator', $this); }
    public function isDeprecated(): bool { return __all_internal_dispatch('ReflectionFunction::isDeprecated', $this); }
    public function getNumberOfParameters() { return __all_internal_dispatch('ReflectionFunction::getNumberOfParameters', $this); }
    public function getNumberOfRequiredParameters() { return __all_internal_dispatch('ReflectionFunction::getNumberOfRequiredParameters', $this); }
    public function getParameters() { return __all_internal_dispatch('ReflectionFunction::getParameters', $this); }
    public function hasReturnType() { return __all_internal_dispatch('ReflectionFunction::hasReturnType', $this); }
    public function getReturnType() { return __all_internal_dispatch('ReflectionFunction::getReturnType', $this); }
    public function getDocComment(): string|false { return __all_internal_dispatch('ReflectionFunction::getDocComment', $this); }
    public function getAttributes($name = null, int $flags = 0) { return __all_internal_dispatch('ReflectionFunction::getAttributes', $this, $name, $flags); }
    public function getClosureScopeClass(): ?ReflectionClass { return __all_internal_dispatch('ReflectionFunction::getClosureScopeClass', $this); }
    public function getClosureCalledClass(): ?ReflectionClass { return __all_internal_dispatch('ReflectionFunction::getClosureCalledClass', $this); }
    public function getClosureThis(): ?object { return __all_internal_dispatch('ReflectionFunction::getClosureThis', $this); }
    public function invoke(...$args) { return __all_internal_dispatch('ReflectionFunction::invoke', $this, $args); }
    public function invokeArgs(array $args) { return __all_internal_dispatch('ReflectionFunction::invoke', $this, $args); }
    public function __toString(): string { return __all_internal_dispatch('ReflectionFunction::__toString', $this); }
}
class ReflectionMethod {
    public string $name = '';
    public string $class = '';
    public function __construct($objectOrMethod, $method = null) { __all_internal_dispatch('ReflectionMethod::__construct', $this, $objectOrMethod, $method); }
    public function getName() { return $this->name; }
    public function getDeclaringClass() { return __all_internal_dispatch('ReflectionMethod::getDeclaringClass', $this); }
    public function isPublic() { return __all_internal_dispatch('ReflectionMethod::isPublic', $this); }
    public function isProtected() { return __all_internal_dispatch('ReflectionMethod::isProtected', $this); }
    public function isPrivate() { return __all_internal_dispatch('ReflectionMethod::isPrivate', $this); }
    public function isStatic() { return __all_internal_dispatch('ReflectionMethod::isStatic', $this); }
    public function isAbstract() { return __all_internal_dispatch('ReflectionMethod::isAbstract', $this); }
    public function isFinal() { return __all_internal_dispatch('ReflectionMethod::isFinal', $this); }
    public function isConstructor() { return __all_internal_dispatch('ReflectionMethod::isConstructor', $this); }
    public function isGenerator() { return __all_internal_dispatch('ReflectionMethod::isGenerator', $this); }
    public function isDeprecated(): bool { return __all_internal_dispatch('ReflectionMethod::isDeprecated', $this); }
    public function getNumberOfParameters() { return __all_internal_dispatch('ReflectionMethod::getNumberOfParameters', $this); }
    public function getNumberOfRequiredParameters() { return __all_internal_dispatch('ReflectionMethod::getNumberOfRequiredParameters', $this); }
    public function getParameters() { return __all_internal_dispatch('ReflectionMethod::getParameters', $this); }
    public function hasReturnType() { return __all_internal_dispatch('ReflectionMethod::hasReturnType', $this); }
    public function getReturnType() { return __all_internal_dispatch('ReflectionMethod::getReturnType', $this); }
    public function getDocComment(): string|false { return __all_internal_dispatch('ReflectionMethod::getDocComment', $this); }
    public function getAttributes($name = null, int $flags = 0) { return __all_internal_dispatch('ReflectionMethod::getAttributes', $this, $name, $flags); }
    public function getClosure(?object $object = null): Closure { return __all_internal_dispatch('ReflectionMethod::getClosure', $this, $object); }
    public function invoke($object, ...$args) { return __all_internal_dispatch('ReflectionMethod::invoke', $this, $object, $args); }
    public function invokeArgs($object, array $args) { return __all_internal_dispatch('ReflectionMethod::invoke', $this, $object, $args); }
    public function __toString(): string { return __all_internal_dispatch('ReflectionMethod::__toString', $this); }
}
class ReflectionClass {
    public const IS_IMPLICIT_ABSTRACT = 16;
    public const IS_EXPLICIT_ABSTRACT = 32;
    public const IS_FINAL = 4;
    public const IS_READONLY = 65536;
    public const SKIP_INITIALIZATION_ON_SERIALIZE = 8;
    public const SKIP_DESTRUCTOR = 16;
    public string $name = '';
    public function __construct(object|string $objectOrClass) { __all_internal_dispatch('ReflectionClass::__construct', $this, $objectOrClass); }
    public function getName() { return $this->name; }
    public function getShortName() { return __all_internal_dispatch('ReflectionClass::getShortName', $this); }
    public function getNamespaceName() { return __all_internal_dispatch('ReflectionClass::getNamespaceName', $this); }
    public function isAbstract() { return __all_internal_dispatch('ReflectionClass::isAbstract', $this); }
    public function isFinal() { return __all_internal_dispatch('ReflectionClass::isFinal', $this); }
    public function isInterface() { return __all_internal_dispatch('ReflectionClass::isInterface', $this); }
    public function isTrait() { return __all_internal_dispatch('ReflectionClass::isTrait', $this); }
    public function isEnum() { return __all_internal_dispatch('ReflectionClass::isEnum', $this); }
    public function isReadOnly() { return __all_internal_dispatch('ReflectionClass::isReadOnly', $this); }
    public function isInstantiable() { return __all_internal_dispatch('ReflectionClass::isInstantiable', $this); }
    public function isInternal(): bool { return __all_internal_dispatch('ReflectionClass::isInternal', $this); }
    public function isUserDefined(): bool { return __all_internal_dispatch('ReflectionClass::isUserDefined', $this); }
    public function getParentClass() { return __all_internal_dispatch('ReflectionClass::getParentClass', $this); }
    public function getInterfaceNames() { return __all_internal_dispatch('ReflectionClass::getInterfaceNames', $this); }
    public function getTraitNames(): array { return __all_internal_dispatch('ReflectionClass::getTraitNames', $this); }
    public function getTraitAliases(): array { return __all_internal_dispatch('ReflectionClass::getTraitAliases', $this); }
    public function implementsInterface(ReflectionClass|string $interface) { return __all_internal_dispatch('ReflectionClass::implementsInterface', $this, $interface); }
    public function hasMethod(string $name) { return __all_internal_dispatch('ReflectionClass::hasMethod', $this, $name); }
    public function getMethod(string $name) { return __all_internal_dispatch('ReflectionClass::getMethod', $this, $name); }
    public function getMethods() { return __all_internal_dispatch('ReflectionClass::getMethods', $this); }
    public function hasProperty(string $name) { return __all_internal_dispatch('ReflectionClass::hasProperty', $this, $name); }
    public function getProperty(string $name) { return __all_internal_dispatch('ReflectionClass::getProperty', $this, $name); }
    public function getProperties() { return __all_internal_dispatch('ReflectionClass::getProperties', $this); }
    public function getDefaultProperties(): array { return __all_internal_dispatch('ReflectionClass::getDefaultProperties', $this); }
    public function hasConstant(string $name) { return __all_internal_dispatch('ReflectionClass::hasConstant', $this, $name); }
    public function getConstant(string $name) { return __all_internal_dispatch('ReflectionClass::getConstant', $this, $name); }
    public function getConstants() { return __all_internal_dispatch('ReflectionClass::getConstants', $this); }
    public function getReflectionConstant(string $name) { return __all_internal_dispatch('ReflectionClass::getReflectionConstant', $this, $name); }
    public function getReflectionConstants(?int $filter = null): array { return __all_internal_dispatch('ReflectionClass::getReflectionConstants', $this, $filter); }
    public function getDocComment(): string|false { return __all_internal_dispatch('ReflectionClass::getDocComment', $this); }
    public function getAttributes(?string $name = null, int $flags = 0) { return __all_internal_dispatch('ReflectionClass::getAttributes', $this, $name, $flags); }
    public function newInstance(...$args) { return __all_internal_dispatch('ReflectionClass::newInstance', $this, $args); }
    public function newInstanceArgs(array $args = []) { return __all_internal_dispatch('ReflectionClass::newInstance', $this, $args); }
    public function newInstanceWithoutConstructor() { return __all_internal_dispatch('ReflectionClass::newInstanceWithoutConstructor', $this); }
    public function newLazyGhost(callable $initializer, int $options = 0): object { return __all_internal_dispatch('ReflectionClass::newLazyGhost', $this, $initializer, $options); }
    public function newLazyProxy(callable $factory, int $options = 0): object { return __all_internal_dispatch('ReflectionClass::newLazyProxy', $this, $factory, $options); }
    public function resetAsLazyGhost(object $object, callable $initializer, int $options = 0): void { __all_internal_dispatch('ReflectionClass::resetAsLazyGhost', $this, $object, $initializer, $options); }
    public function resetAsLazyProxy(object $object, callable $factory, int $options = 0): void { __all_internal_dispatch('ReflectionClass::resetAsLazyProxy', $this, $object, $factory, $options); }
    public function initializeLazyObject(object $object): object { return __all_internal_dispatch('ReflectionClass::initializeLazyObject', $this, $object); }
    public function isUninitializedLazyObject(object $object): bool { return __all_internal_dispatch('ReflectionClass::isUninitializedLazyObject', $this, $object); }
    public function markLazyObjectAsInitialized(object $object): object { return __all_internal_dispatch('ReflectionClass::markLazyObjectAsInitialized', $this, $object); }
    public function getLazyInitializer(object $object): ?callable { return __all_internal_dispatch('ReflectionClass::getLazyInitializer', $this, $object); }
    public function __toString(): string { return __all_internal_dispatch('ReflectionClass::__toString', $this); }
}
class ReflectionObject extends ReflectionClass {
    public function __construct(object $object) { __all_internal_dispatch('ReflectionClass::__construct', $this, $object); }
}
class ReflectionClassConstant {
    public const IS_PUBLIC = 1;
    public const IS_PROTECTED = 2;
    public const IS_PRIVATE = 4;
    public const IS_FINAL = 5;
    public string $name = '';
    public string $class = '';
    public function __construct($class, string $constant) { __all_internal_dispatch('ReflectionClassConstant::__construct', $this, $class, $constant); }
    public function getName(): string { return $this->name; }
    public function getValue(): mixed { return __all_internal_dispatch('ReflectionClassConstant::getValue', $this); }
    public function isPublic(): bool { return __all_internal_dispatch('ReflectionClassConstant::isPublic', $this); }
    public function isProtected(): bool { return __all_internal_dispatch('ReflectionClassConstant::isProtected', $this); }
    public function isPrivate(): bool { return __all_internal_dispatch('ReflectionClassConstant::isPrivate', $this); }
    public function isFinal(): bool { return __all_internal_dispatch('ReflectionClassConstant::isFinal', $this); }
    public function getDocComment(): string|false { return __all_internal_dispatch('ReflectionClassConstant::getDocComment', $this); }
    public function getDeclaringClass(): ReflectionClass { return __all_internal_dispatch('ReflectionClassConstant::getDeclaringClass', $this); }
    public function getAttributes(?string $name = null, int $flags = 0): array { return __all_internal_dispatch('ReflectionClassConstant::getAttributes', $this, $name, $flags); }
    public function __toString(): string { return __all_internal_dispatch('ReflectionClassConstant::__toString', $this); }
}
class ReflectionConstant {
    public string $name = '';
    public function __construct(string $name) { __all_internal_dispatch('ReflectionConstant::__construct', $this, $name); }
    public function getName(): string { return $this->name; }
    public function getValue(): mixed { return __all_internal_dispatch('ReflectionConstant::getValue', $this); }
    public function isDeprecated(): bool { return __all_internal_dispatch('ReflectionConstant::isDeprecated', $this); }
    public function getNamespaceName(): string { return __all_internal_dispatch('ReflectionConstant::getNamespaceName', $this); }
    public function getShortName(): string { return __all_internal_dispatch('ReflectionConstant::getShortName', $this); }
    public function inNamespace(): bool { return __all_internal_dispatch('ReflectionConstant::inNamespace', $this); }
    public function getAttributes(?string $name = null, int $flags = 0): array { return __all_internal_dispatch('ReflectionConstant::getAttributes', $this, $name, $flags); }
    public function __toString(): string { return __all_internal_dispatch('ReflectionConstant::__toString', $this); }
}
class ArrayIterator implements Iterator, ArrayAccess, Countable {
    public function __construct($array = [], int $flags = 0) { __all_internal_dispatch('ArrayIterator::__construct', $this, $array, $flags); }
    public function rewind(): void { __all_internal_dispatch('ArrayIterator::rewind', $this); }
    public function valid(): bool { return __all_internal_dispatch('ArrayIterator::valid', $this); }
    public function current(): mixed { return __all_internal_dispatch('ArrayIterator::current', $this); }
    public function key(): mixed { return __all_internal_dispatch('ArrayIterator::key', $this); }
    public function next(): void { __all_internal_dispatch('ArrayIterator::next', $this); }
    public function offsetExists(mixed $key): bool { return __all_internal_dispatch('ArrayContainer::offsetExists', $this, $key); }
    public function offsetGet(mixed $key): mixed { return __all_internal_dispatch('ArrayContainer::offsetGet', $this, $key); }
    public function offsetSet(mixed $key, mixed $value): void { __all_internal_dispatch('ArrayContainer::offsetSet', $this, $key, $value); }
    public function offsetUnset(mixed $key): void { __all_internal_dispatch('ArrayContainer::offsetUnset', $this, $key); }
    public function count(): int { return __all_internal_dispatch('ArrayContainer::count', $this); }
    public function getArrayCopy(): array { return __all_internal_dispatch('ArrayContainer::getArrayCopy', $this); }
    public function append(mixed $value): void { __all_internal_dispatch('ArrayContainer::append', $this, $value); }
    public function seek(int $offset): void { __all_internal_dispatch('ArrayIterator::seek', $this, $offset); }
    public function getFlags(): int { return __all_internal_dispatch('ArrayContainer::getFlags', $this); }
    public function __debugInfo(): array { return __all_internal_dispatch('ArrayIterator::__debugInfo', $this); }
}
class EmptyIterator implements Iterator {
    public function current(): never { throw new BadMethodCallException('Accessing the value of an EmptyIterator'); }
    public function next(): void {}
    public function key(): never { throw new BadMethodCallException('Accessing the key of an EmptyIterator'); }
    public function valid(): bool { return false; }
    public function rewind(): void {}
}
class ArrayObject implements IteratorAggregate, ArrayAccess, Countable {
    public const STD_PROP_LIST = 1;
    public const ARRAY_AS_PROPS = 2;
    public function __construct($array = [], int $flags = 0, string $iteratorClass = 'ArrayIterator') { __all_internal_dispatch('ArrayObject::__construct', $this, $array, $flags, $iteratorClass); }
    public function getIterator(): Iterator { return __all_internal_dispatch('ArrayObject::getIterator', $this); }
    public function offsetExists(mixed $key): bool { return __all_internal_dispatch('ArrayContainer::offsetExists', $this, $key); }
    public function offsetGet(mixed $key): mixed { return __all_internal_dispatch('ArrayContainer::offsetGet', $this, $key); }
    public function offsetSet(mixed $key, mixed $value): void { __all_internal_dispatch('ArrayContainer::offsetSet', $this, $key, $value); }
    public function offsetUnset(mixed $key): void { __all_internal_dispatch('ArrayContainer::offsetUnset', $this, $key); }
    public function count(): int { return __all_internal_dispatch('ArrayContainer::count', $this); }
    public function getArrayCopy(): array { return __all_internal_dispatch('ArrayContainer::getArrayCopy', $this); }
    public function exchangeArray(mixed $array): array { return __all_internal_dispatch('ArrayObject::exchangeArray', $this, $array); }
    public function append(mixed $value): void { __all_internal_dispatch('ArrayContainer::append', $this, $value); }
    public function __debugInfo(): array { return __all_internal_dispatch('ArrayObject::__debugInfo', $this); }
}
final class Closure {
    private function __construct() {}
    public static function bind(Closure $closure, ?object $newThis, object|string|null $newScope = 'static'): ?Closure { return null; }
    public function bindTo(?object $newThis, object|string|null $newScope = 'static'): ?Closure { return null; }
    public function call(object $newThis, mixed ...$args): mixed { return null; }
    public static function fromCallable(callable $callback): Closure { return $callback; }
    public static function getCurrent(): Closure { return __all_internal_dispatch('Closure::getCurrent'); }
}
#[Attribute(1)]
final class AllowDynamicProperties {
    public function __construct() {}
}
#[Attribute(87)]
final class Deprecated {
    public public(set) readonly ?string $message;
    public public(set) readonly ?string $since;
    public function __construct(?string $message = null, ?string $since = null) {
        $this->message = $message;
        $this->since = $since;
    }
}
#[Attribute(6)]
final class NoDiscard {
    public public(set) readonly ?string $message;
    public function __construct(?string $message = null) {
        $this->message = $message;
    }
}
#[Attribute(4)]
final class ReturnTypeWillChange {
    public function __construct() {}
}
#[Attribute(12)]
final class Override {
    public function __construct() {}
}
#[Attribute(127)]
final class DelayedTargetValidation {
    public function __construct() {}
}
final class WeakReference {
    public function __construct() { __all_internal_dispatch('WeakReference::__construct', $this); }
    public static function create(object $object): WeakReference { return __all_internal_dispatch('WeakReference::create', $object); }
    public function get(): ?object { return __all_internal_dispatch('WeakReference::get', $this); }
}
final class WeakMapIterator implements Iterator {
    public function rewind(): void { __all_internal_dispatch('WeakMapIterator::rewind', $this); }
    public function valid(): bool { return __all_internal_dispatch('WeakMapIterator::valid', $this); }
    public function &current(): mixed { return __all_internal_dispatch('WeakMapIterator::current', $this); }
    public function key(): mixed { return __all_internal_dispatch('WeakMapIterator::key', $this); }
    public function next(): void { __all_internal_dispatch('WeakMapIterator::next', $this); }
}
final class WeakMap implements ArrayAccess, Countable, IteratorAggregate {
    public function __construct() { __all_internal_dispatch('WeakMap::__construct', $this); }
    public function offsetExists($object): bool { return __all_internal_dispatch('WeakMap::offsetExists', $this, $object); }
    public function &offsetGet($object): mixed { return __all_internal_dispatch('WeakMap::offsetGet', $this, $object); }
    public function offsetSet($object, mixed $value): void { __all_internal_dispatch('WeakMap::offsetSet', $this, $object, $value); }
    public function offsetUnset($object): void { __all_internal_dispatch('WeakMap::offsetUnset', $this, $object); }
    public function count(): int { return __all_internal_dispatch('WeakMap::count', $this); }
    public function getIterator(): Iterator { return __all_internal_dispatch('WeakMap::getIterator', $this); }
}
interface Random\Engine {
    public function generate(): string;
}
interface Random\CryptoSafeEngine extends Random\Engine {
}
class Random\RandomError extends Error {
}
class Random\BrokenRandomEngineError extends Random\RandomError {
}
class Random\RandomException extends Exception {
}
final class Random\Engine\Mt19937 implements Random\Engine {
    public function __construct(?int $seed = null, int $mode = 0) {
        __all_internal_dispatch('Random\Engine\Mt19937::__construct', $this, $seed, $mode);
    }
    public function generate(): string {
        return __all_internal_dispatch('Random\Engine\Mt19937::generate', $this);
    }
    public function __serialize(): array {
        return __all_internal_dispatch('Random\Engine\Mt19937::__serialize', $this);
    }
    public function __unserialize(array $data): void {
        __all_internal_dispatch('Random\Engine\Mt19937::__unserialize', $this, $data);
    }
    public function __debugInfo(): array {
        return __all_internal_dispatch('Random\Engine\Mt19937::__debugInfo', $this);
    }
}
final class Random\Engine\PcgOneseq128XslRr64 implements Random\Engine {
    public function __construct(string|int|null $seed = null) {
        __all_internal_dispatch('Random\Engine\PcgOneseq128XslRr64::__construct', $this, $seed);
    }
    public function generate(): string {
        return __all_internal_dispatch('Random\Engine\PcgOneseq128XslRr64::generate', $this);
    }
    public function jump(int $advance): void {
        __all_internal_dispatch('Random\Engine\PcgOneseq128XslRr64::jump', $this, $advance);
    }
    public function __serialize(): array {
        return __all_internal_dispatch('Random\Engine\PcgOneseq128XslRr64::__serialize', $this);
    }
    public function __unserialize(array $data): void {
        __all_internal_dispatch('Random\Engine\PcgOneseq128XslRr64::__unserialize', $this, $data);
    }
    public function __debugInfo(): array {
        return __all_internal_dispatch('Random\Engine\PcgOneseq128XslRr64::__debugInfo', $this);
    }
}
final class Random\Engine\Xoshiro256StarStar implements Random\Engine {
    public function __construct(string|int|null $seed = null) {
        __all_internal_dispatch('Random\Engine\Xoshiro256StarStar::__construct', $this, $seed);
    }
    public function generate(): string {
        return __all_internal_dispatch('Random\Engine\Xoshiro256StarStar::generate', $this);
    }
    public function jump(): void {
        __all_internal_dispatch('Random\Engine\Xoshiro256StarStar::jump', $this);
    }
    public function jumpLong(): void {
        __all_internal_dispatch('Random\Engine\Xoshiro256StarStar::jumpLong', $this);
    }
    public function __serialize(): array {
        return __all_internal_dispatch('Random\Engine\Xoshiro256StarStar::__serialize', $this);
    }
    public function __unserialize(array $data): void {
        __all_internal_dispatch('Random\Engine\Xoshiro256StarStar::__unserialize', $this, $data);
    }
    public function __debugInfo(): array {
        return __all_internal_dispatch('Random\Engine\Xoshiro256StarStar::__debugInfo', $this);
    }
}
final class Random\Engine\Secure implements Random\CryptoSafeEngine {
    public function generate(): string {
        return __all_internal_dispatch('Random\Engine\Secure::generate', $this);
    }
}
enum Random\IntervalBoundary {
    case ClosedOpen;
    case ClosedClosed;
    case OpenClosed;
    case OpenOpen;
}
final class Random\Randomizer {
    public readonly Random\Engine $engine;
    public function __construct(?Random\Engine $engine = null) {
        $this->engine = $engine ?? new Random\Engine\Secure();
    }
    public function nextInt(): int {
        return __all_internal_dispatch('Random\Randomizer::nextInt', $this);
    }
    public function nextFloat(): float {
        return __all_internal_dispatch('Random\Randomizer::nextFloat', $this);
    }
    public function getFloat(float $min, float $max, Random\IntervalBoundary $boundary = Random\IntervalBoundary::ClosedOpen): float {
        return __all_internal_dispatch('Random\Randomizer::getFloat', $this, $min, $max, $boundary);
    }
    public function getInt(int $min, int $max): int {
        return __all_internal_dispatch('Random\Randomizer::getInt', $this, $min, $max);
    }
    public function getBytes(int $length): string {
        return __all_internal_dispatch('Random\Randomizer::getBytes', $this, $length);
    }
    public function getBytesFromString(string $string, int $length): string {
        return __all_internal_dispatch('Random\Randomizer::getBytesFromString', $this, $string, $length);
    }
    public function shuffleArray(array $array): array {
        return __all_internal_dispatch('Random\Randomizer::shuffleArray', $this, $array);
    }
    public function shuffleBytes(string $bytes): string {
        return __all_internal_dispatch('Random\Randomizer::shuffleBytes', $this, $bytes);
    }
    public function pickArrayKeys(array $array, int $num): array {
        return __all_internal_dispatch('Random\Randomizer::pickArrayKeys', $this, $array, $num);
    }
    public function __serialize(): array {
        return __all_internal_dispatch('Random\Randomizer::__serialize', $this);
    }
    public function __unserialize(array $data): void {
        __all_internal_dispatch('Random\Randomizer::__unserialize', $this, $data);
    }
}
class Filter\FilterException extends Exception {}
class Filter\FilterFailedException extends Filter\FilterException {}
enum Uri\UriComparisonMode {
    case IncludeFragment;
    case ExcludeFragment;
}
class Uri\UriError extends Error {}
class Uri\UriException extends Exception {}
class Uri\InvalidUriException extends Uri\UriException {}
enum Uri\WhatWg\UrlValidationErrorType {
    case DomainInvalidCodePoint;
    case DomainToAscii;
    case DomainToUnicode;
    case FileInvalidWindowsDriveLetter;
    case FileInvalidWindowsDriveLetterHost;
    case HostInvalidCodePoint;
    case HostMissing;
    case InvalidCredentials;
    case InvalidReverseSoldius;
    case InvalidUrlUnit;
    case Ipv4EmptyPart;
    case Ipv4InIpv6InvalidCodePoint;
    case Ipv4InIpv6OutOfRangePart;
    case Ipv4InIpv6TooFewParts;
    case Ipv4InIpv6TooManyPieces;
    case Ipv4NonDecimalPart;
    case Ipv4NonNumericPart;
    case Ipv4OutOfRangePart;
    case Ipv4TooManyParts;
    case Ipv6InvalidCodePoint;
    case Ipv6InvalidCompression;
    case Ipv6MultipleCompression;
    case Ipv6TooFewPieces;
    case Ipv6TooManyPieces;
    case Ipv6Unclosed;
    case MissingSchemeNonRelativeUrl;
    case PortInvalid;
    case PortOutOfRange;
    case SpecialSchemeMissingFollowingSolidus;
}
readonly class Uri\WhatWg\UrlValidationError {
    public string $context;
    public Uri\WhatWg\UrlValidationErrorType $type;
    public bool $failure;
    public function __construct(string $context, Uri\WhatWg\UrlValidationErrorType $type, bool $failure) {
        $this->context = $context;
        $this->type = $type;
        $this->failure = $failure;
    }
}
class Uri\WhatWg\InvalidUrlException extends Uri\InvalidUriException {
    public readonly array $errors;
    public function __construct(string $message = '', array $errors = [], int $code = 0, ?Throwable $previous = null) {
        if (!array_is_list($errors)) {
            throw new ValueError('Uri\WhatWg\InvalidUrlException::__construct(): Argument #2 ($errors) must be a list of Uri\WhatWg\UrlValidationError');
        }
        foreach ($errors as $e) {
            if (!($e instanceof Uri\WhatWg\UrlValidationError)) {
                throw new ValueError('Uri\WhatWg\InvalidUrlException::__construct(): Argument #2 ($errors) must be a list of Uri\WhatWg\UrlValidationError');
            }
        }
        parent::__construct($message, $code, $previous);
        $this->errors = $errors;
    }
}
final readonly class Uri\Rfc3986\Uri {
    public static function parse(string $uri, ?Uri\Rfc3986\Uri $baseUrl = null): ?static { return __all_internal_dispatch('Uri\Rfc3986\Uri::parse', $uri, $baseUrl); }
    public function __construct(string $uri, ?Uri\Rfc3986\Uri $baseUrl = null) { __all_internal_dispatch('Uri\Rfc3986\Uri::__construct', $this, $uri, $baseUrl); }
    public function getScheme(): ?string { return __all_internal_dispatch('Uri\Rfc3986\Uri::get', $this, 'scheme'); }
    public function getRawScheme(): ?string { return __all_internal_dispatch('Uri\Rfc3986\Uri::get', $this, 'raw_scheme'); }
    public function getUserInfo(): ?string { return __all_internal_dispatch('Uri\Rfc3986\Uri::getUserInfo', $this, false); }
    public function getRawUserInfo(): ?string { return __all_internal_dispatch('Uri\Rfc3986\Uri::getUserInfo', $this, true); }
    public function getUsername(): ?string { return __all_internal_dispatch('Uri\Rfc3986\Uri::get', $this, 'username'); }
    public function getRawUsername(): ?string { return __all_internal_dispatch('Uri\Rfc3986\Uri::get', $this, 'raw_username'); }
    public function getPassword(): ?string { return __all_internal_dispatch('Uri\Rfc3986\Uri::get', $this, 'password'); }
    public function getRawPassword(): ?string { return __all_internal_dispatch('Uri\Rfc3986\Uri::get', $this, 'raw_password'); }
    public function getHost(): ?string { return __all_internal_dispatch('Uri\Rfc3986\Uri::get', $this, 'host'); }
    public function getRawHost(): ?string { return __all_internal_dispatch('Uri\Rfc3986\Uri::get', $this, 'raw_host'); }
    public function getPort(): ?int { return __all_internal_dispatch('Uri\Rfc3986\Uri::getPort', $this); }
    public function getPath(): string { return __all_internal_dispatch('Uri\Rfc3986\Uri::get', $this, 'path'); }
    public function getRawPath(): string { return __all_internal_dispatch('Uri\Rfc3986\Uri::get', $this, 'raw_path'); }
    public function getQuery(): ?string { return __all_internal_dispatch('Uri\Rfc3986\Uri::get', $this, 'query'); }
    public function getRawQuery(): ?string { return __all_internal_dispatch('Uri\Rfc3986\Uri::get', $this, 'raw_query'); }
    public function getFragment(): ?string { return __all_internal_dispatch('Uri\Rfc3986\Uri::get', $this, 'fragment'); }
    public function getRawFragment(): ?string { return __all_internal_dispatch('Uri\Rfc3986\Uri::get', $this, 'raw_fragment'); }
    public function toString(): string { return __all_internal_dispatch('Uri\Rfc3986\Uri::get', $this, 'norm_str'); }
    public function toRawString(): string { return __all_internal_dispatch('Uri\Rfc3986\Uri::get', $this, 'raw_str'); }
    public function resolve(string $uri): static { return __all_internal_dispatch('Uri\Rfc3986\Uri::resolve', $this, $uri); }
    public function equals(object $uri, Uri\UriComparisonMode $comparisonMode = Uri\UriComparisonMode::ExcludeFragment): bool { return __all_internal_dispatch('Uri\Rfc3986\Uri::equals', $this, $uri, $comparisonMode); }
    public function withScheme(?string $scheme): static { return __all_internal_dispatch('Uri\Rfc3986\Uri::with', $this, 'scheme', $scheme); }
    public function withUserInfo(?string $userinfo): static { return __all_internal_dispatch('Uri\Rfc3986\Uri::with', $this, 'userinfo', $userinfo); }
    public function withHost(?string $host): static { return __all_internal_dispatch('Uri\Rfc3986\Uri::with', $this, 'host', $host); }
    public function withPort(?int $port): static { return __all_internal_dispatch('Uri\Rfc3986\Uri::with', $this, 'port', $port); }
    public function withPath(string $path): static { return __all_internal_dispatch('Uri\Rfc3986\Uri::with', $this, 'path', $path); }
    public function withQuery(?string $query): static { return __all_internal_dispatch('Uri\Rfc3986\Uri::with', $this, 'query', $query); }
    public function withFragment(?string $fragment): static { return __all_internal_dispatch('Uri\Rfc3986\Uri::with', $this, 'fragment', $fragment); }
    public function __serialize(): array { return __all_internal_dispatch('Uri\Rfc3986\Uri::__serialize', $this); }
    public function __unserialize(array $data): void { __all_internal_dispatch('Uri\Rfc3986\Uri::__unserialize', $this, $data); }
    public function __debugInfo(): array { return __all_internal_dispatch('Uri\Rfc3986\Uri::__debugInfo', $this); }
}
final readonly class Uri\WhatWg\Url {
    public static function parse(string $uri, ?Uri\WhatWg\Url $baseUrl = null, &$errors = null): ?static { return __all_internal_dispatch('Uri\WhatWg\Url::parse', $uri, $baseUrl, $errors); }
    public function __construct(string $uri, ?Uri\WhatWg\Url $baseUrl = null, &$softErrors = null) { __all_internal_dispatch('Uri\WhatWg\Url::__construct', $this, $uri, $baseUrl, $softErrors); }
    public function getScheme(): string { return __all_internal_dispatch('Uri\WhatWg\Url::get', $this, 'scheme'); }
    public function getUsername(): ?string { return __all_internal_dispatch('Uri\WhatWg\Url::getUserPass', $this, 'username'); }
    public function getPassword(): ?string { return __all_internal_dispatch('Uri\WhatWg\Url::getUserPass', $this, 'password'); }
    public function getAsciiHost(): ?string { return __all_internal_dispatch('Uri\WhatWg\Url::get', $this, 'ascii_host'); }
    public function getUnicodeHost(): ?string { return __all_internal_dispatch('Uri\WhatWg\Url::get', $this, 'unicode_host'); }
    public function getPort(): ?int { return __all_internal_dispatch('Uri\WhatWg\Url::getPort', $this); }
    public function getPath(): string { return __all_internal_dispatch('Uri\WhatWg\Url::get', $this, 'path'); }
    public function getQuery(): ?string { return __all_internal_dispatch('Uri\WhatWg\Url::get', $this, 'query'); }
    public function getFragment(): ?string { return __all_internal_dispatch('Uri\WhatWg\Url::get', $this, 'fragment'); }
    public function toAsciiString(): string { return __all_internal_dispatch('Uri\WhatWg\Url::get', $this, 'ascii_str'); }
    public function toUnicodeString(): string { return __all_internal_dispatch('Uri\WhatWg\Url::get', $this, 'unicode_str'); }
    public function resolve(string $uri, &$softErrors = null): static { return __all_internal_dispatch('Uri\WhatWg\Url::resolve', $this, $uri, $softErrors); }
    public function equals(object $url, Uri\UriComparisonMode $comparisonMode = Uri\UriComparisonMode::ExcludeFragment): bool { return __all_internal_dispatch('Uri\WhatWg\Url::equals', $this, $url, $comparisonMode); }
    public function withScheme(string $scheme): static { return __all_internal_dispatch('Uri\WhatWg\Url::with', $this, 'scheme', $scheme); }
    public function withUsername(?string $username): static { return __all_internal_dispatch('Uri\WhatWg\Url::with', $this, 'username', $username); }
    public function withPassword(?string $password): static { return __all_internal_dispatch('Uri\WhatWg\Url::with', $this, 'password', $password); }
    public function withHost(?string $host): static { return __all_internal_dispatch('Uri\WhatWg\Url::with', $this, 'host', $host); }
    public function withPort(?int $port): static { return __all_internal_dispatch('Uri\WhatWg\Url::with', $this, 'port', $port); }
    public function withPath(string $path): static { return __all_internal_dispatch('Uri\WhatWg\Url::with', $this, 'path', $path); }
    public function withQuery(?string $query): static { return __all_internal_dispatch('Uri\WhatWg\Url::with', $this, 'query', $query); }
    public function withFragment(?string $fragment): static { return __all_internal_dispatch('Uri\WhatWg\Url::with', $this, 'fragment', $fragment); }
    public function __serialize(): array { return __all_internal_dispatch('Uri\WhatWg\Url::__serialize', $this); }
    public function __unserialize(array $data): void { __all_internal_dispatch('Uri\WhatWg\Url::__unserialize', $this, $data); }
    public function __debugInfo(): array { return __all_internal_dispatch('Uri\WhatWg\Url::__debugInfo', $this); }
}
class XMLWriter {
    public function openUri(string $uri): bool { return __all_internal_dispatch('XMLWriter::openUri', $this, $uri, 'XMLWriter::openUri', 1); }
    public static function toUri(string $uri): static { return __all_internal_dispatch('XMLWriter::toUri', $uri); }
    public function openMemory(): bool { return __all_internal_dispatch('XMLWriter::openMemory', $this); }
    public static function toMemory(): static { return __all_internal_dispatch('XMLWriter::toMemory'); }
    public static function toStream($stream): static { return __all_internal_dispatch('XMLWriter::toStream', $stream); }
    public function setIndent(bool $enable): bool { return __all_internal_dispatch('XMLWriter::setIndent', $this, $enable); }
    public function setIndentString(string $indentation): bool { return __all_internal_dispatch('XMLWriter::setIndentString', $this, $indentation); }
    public function startComment(): bool { return __all_internal_dispatch('XMLWriter::startComment', $this); }
    public function endComment(): bool { return __all_internal_dispatch('XMLWriter::endComment', $this); }
    public function startAttribute(string $name): bool { return __all_internal_dispatch('XMLWriter::startAttribute', $this, $name, 'XMLWriter::startAttribute', 1); }
    public function endAttribute(): bool { return __all_internal_dispatch('XMLWriter::endAttribute', $this); }
    public function writeAttribute(string $name, string $value): bool { return __all_internal_dispatch('XMLWriter::writeAttribute', $this, $name, $value, 'XMLWriter::writeAttribute', 1); }
    public function startAttributeNs(?string $prefix, string $name, ?string $namespace): bool { return __all_internal_dispatch('XMLWriter::startAttributeNs', $this, $prefix, $name, $namespace, 'XMLWriter::startAttributeNs', 1); }
    public function writeAttributeNs(?string $prefix, string $name, ?string $namespace, string $value): bool { return __all_internal_dispatch('XMLWriter::writeAttributeNs', $this, $prefix, $name, $namespace, $value, 'XMLWriter::writeAttributeNs', 1); }
    public function startElement(string $name): bool { return __all_internal_dispatch('XMLWriter::startElement', $this, $name, 'XMLWriter::startElement'); }
    public function endElement(): bool { return __all_internal_dispatch('XMLWriter::endElement', $this, false); }
    public function fullEndElement(): bool { return __all_internal_dispatch('XMLWriter::endElement', $this, true); }
    public function startElementNs(?string $prefix, string $name, ?string $namespace): bool { return __all_internal_dispatch('XMLWriter::startElementNs', $this, $prefix, $name, $namespace, 'XMLWriter::startElementNs'); }
    public function writeElement(string $name, ?string $content = null): bool { return __all_internal_dispatch('XMLWriter::writeElement', $this, $name, $content, 'XMLWriter::writeElement'); }
    public function writeElementNs(?string $prefix, string $name, ?string $namespace, ?string $content = null): bool { return __all_internal_dispatch('XMLWriter::writeElementNs', $this, $prefix, $name, $namespace, $content, 'XMLWriter::writeElementNs'); }
    public function startPi(string $target): bool { return __all_internal_dispatch('XMLWriter::startPi', $this, $target, 'XMLWriter::startPi', 1); }
    public function endPi(): bool { return __all_internal_dispatch('XMLWriter::endPi', $this); }
    public function writePi(string $target, string $content): bool { return __all_internal_dispatch('XMLWriter::writePi', $this, $target, $content, 'XMLWriter::writePi', 1); }
    public function startCdata(): bool { return __all_internal_dispatch('XMLWriter::startCdata', $this); }
    public function endCdata(): bool { return __all_internal_dispatch('XMLWriter::endCdata', $this); }
    public function writeCdata(string $content): bool { return __all_internal_dispatch('XMLWriter::writeCdata', $this, $content); }
    public function text(string $content): bool { return __all_internal_dispatch('XMLWriter::text', $this, $content); }
    public function writeRaw(string $content): bool { return __all_internal_dispatch('XMLWriter::writeRaw', $this, $content); }
    public function startDocument(?string $version = '1.0', ?string $encoding = null, ?string $standalone = null): bool { return __all_internal_dispatch('XMLWriter::startDocument', $this, $version, $encoding, $standalone); }
    public function endDocument(): bool { return __all_internal_dispatch('XMLWriter::endDocument', $this); }
    public function writeComment(string $content): bool { return __all_internal_dispatch('XMLWriter::writeComment', $this, $content); }
    public function startDtd(string $qualifiedName, ?string $publicId = null, ?string $systemId = null): bool { return __all_internal_dispatch('XMLWriter::startDtd', $this, $qualifiedName, $publicId, $systemId); }
    public function endDtd(): bool { return __all_internal_dispatch('XMLWriter::endDtd', $this); }
    public function writeDtd(string $name, ?string $publicId = null, ?string $systemId = null, ?string $content = null): bool { return __all_internal_dispatch('XMLWriter::writeDtd', $this, $name, $publicId, $systemId, $content); }
    public function startDtdElement(string $qualifiedName): bool { return __all_internal_dispatch('XMLWriter::startDtdElement', $this, $qualifiedName); }
    public function endDtdElement(): bool { return __all_internal_dispatch('XMLWriter::endDtdElement', $this); }
    public function writeDtdElement(string $name, string $content): bool { return __all_internal_dispatch('XMLWriter::writeDtdElement', $this, $name, $content); }
    public function startDtdAttlist(string $name): bool { return __all_internal_dispatch('XMLWriter::startDtdAttlist', $this, $name); }
    public function endDtdAttlist(): bool { return __all_internal_dispatch('XMLWriter::endDtdAttlist', $this); }
    public function writeDtdAttlist(string $name, string $content): bool { return __all_internal_dispatch('XMLWriter::writeDtdAttlist', $this, $name, $content); }
    public function startDtdEntity(string $name, bool $isParam): bool { return __all_internal_dispatch('XMLWriter::startDtdEntity', $this, $name, $isParam); }
    public function endDtdEntity(): bool { return __all_internal_dispatch('XMLWriter::endDtdEntity', $this); }
    public function writeDtdEntity(string $name, string $content, bool $isParam = false, ?string $publicId = null, ?string $systemId = null, ?string $notationData = null): bool { return __all_internal_dispatch('XMLWriter::writeDtdEntity', $this, $name, $content, $isParam, $publicId, $systemId, $notationData); }
    public function outputMemory(bool $flush = true): string { return __all_internal_dispatch('XMLWriter::outputMemory', $this, $flush); }
    public function flush(bool $empty = true): string|int { return __all_internal_dispatch('XMLWriter::flush', $this, $empty); }
    public function __destruct() { __all_internal_dispatch('XMLWriter::__destruct', $this); }
}
class LibXMLError {
    public int $level;
    public int $code;
    public int $column;
    public string $message;
    public string $file;
    public int $line;
}
final class XMLParser {
    public function __construct() {
        __all_internal_dispatch('XMLParser::__construct', $this);
    }
    public function __clone(): void {
        __all_internal_dispatch('XMLParser::__clone', $this);
    }
}
final class DeflateContext {
    public function __construct() {
        __all_internal_dispatch('DeflateContext::__construct', $this);
    }
    public function __clone(): void {
        __all_internal_dispatch('DeflateContext::__clone', $this);
    }
}
final class InflateContext {
    public function __construct() {
        __all_internal_dispatch('InflateContext::__construct', $this);
    }
    public function __clone(): void {
        __all_internal_dispatch('InflateContext::__clone', $this);
    }
}
class XMLReader {
    public const int NONE = 0;
    public const int ELEMENT = 1;
    public const int ATTRIBUTE = 2;
    public const int TEXT = 3;
    public const int CDATA = 4;
    public const int ENTITY_REF = 5;
    public const int ENTITY = 6;
    public const int PI = 7;
    public const int COMMENT = 8;
    public const int DOC = 9;
    public const int DOC_TYPE = 10;
    public const int DOC_FRAGMENT = 11;
    public const int NOTATION = 12;
    public const int WHITESPACE = 13;
    public const int SIGNIFICANT_WHITESPACE = 14;
    public const int END_ELEMENT = 15;
    public const int END_ENTITY = 16;
    public const int XML_DECLARATION = 17;
    public const int LOADDTD = 1;
    public const int DEFAULTATTRS = 2;
    public const int VALIDATE = 3;
    public const int SUBST_ENTITIES = 4;

    public int $attributeCount { get => __all_internal_dispatch('XMLReader::getProp', $this, 'attributeCount'); }
    public string $baseURI { get => __all_internal_dispatch('XMLReader::getProp', $this, 'baseURI'); }
    public int $depth { get => __all_internal_dispatch('XMLReader::getProp', $this, 'depth'); }
    public bool $hasAttributes { get => __all_internal_dispatch('XMLReader::getProp', $this, 'hasAttributes'); }
    public bool $hasValue { get => __all_internal_dispatch('XMLReader::getProp', $this, 'hasValue'); }
    public bool $isDefault { get => __all_internal_dispatch('XMLReader::getProp', $this, 'isDefault'); }
    public bool $isEmptyElement { get => __all_internal_dispatch('XMLReader::getProp', $this, 'isEmptyElement'); }
    public string $localName { get => __all_internal_dispatch('XMLReader::getProp', $this, 'localName'); }
    public string $name { get => __all_internal_dispatch('XMLReader::getProp', $this, 'name'); }
    public string $namespaceURI { get => __all_internal_dispatch('XMLReader::getProp', $this, 'namespaceURI'); }
    public int $nodeType { get => __all_internal_dispatch('XMLReader::getProp', $this, 'nodeType'); }
    public string $prefix { get => __all_internal_dispatch('XMLReader::getProp', $this, 'prefix'); }
    public string $value { get => __all_internal_dispatch('XMLReader::getProp', $this, 'value'); }
    public string $xmlLang { get => __all_internal_dispatch('XMLReader::getProp', $this, 'xmlLang'); }

    public function close(): bool { return __all_internal_dispatch('XMLReader::close', $this); }
    public function getAttribute(string $name): ?string { return __all_internal_dispatch('XMLReader::getAttribute', $this, $name); }
    public function getAttributeNo(int $index): ?string { return __all_internal_dispatch('XMLReader::getAttributeNo', $this, $index); }
    public function getAttributeNs(string $name, ?string $namespace): ?string { return __all_internal_dispatch('XMLReader::getAttributeNs', $this, $name, $namespace); }
    public function getParserProperty(int $property): bool { return __all_internal_dispatch('XMLReader::getParserProperty', $this, $property); }
    public function isValid(): bool { return __all_internal_dispatch('XMLReader::isValid', $this); }
    public function lookupNamespace(string $prefix): ?string { return __all_internal_dispatch('XMLReader::lookupNamespace', $this, $prefix); }
    public function moveToAttribute(string $name): bool { return __all_internal_dispatch('XMLReader::moveToAttribute', $this, $name); }
    public function moveToAttributeNo(int $index): bool { return __all_internal_dispatch('XMLReader::moveToAttributeNo', $this, $index); }
    public function moveToAttributeNs(string $name, ?string $namespace): bool { return __all_internal_dispatch('XMLReader::moveToAttributeNs', $this, $name, $namespace); }
    public function moveToElement(): bool { return __all_internal_dispatch('XMLReader::moveToElement', $this); }
    public function moveToFirstAttribute(): bool { return __all_internal_dispatch('XMLReader::moveToFirstAttribute', $this); }
    public function moveToNextAttribute(): bool { return __all_internal_dispatch('XMLReader::moveToNextAttribute', $this); }
    public function read(): bool { return __all_internal_dispatch('XMLReader::read', $this); }
    public function next(?string $name = null): bool { return __all_internal_dispatch('XMLReader::next', $this, $name); }
    public static function open(string $uri, ?string $encoding = null, int $flags = 0) { return __all_internal_dispatch('XMLReader::open', $uri, $encoding, $flags); }
    public static function fromUri(string $uri, ?string $encoding = null, int $flags = 0): static { return __all_internal_dispatch('XMLReader::fromUri', $uri, $encoding, $flags); }
    public static function fromStream($stream, ?string $encoding = null, int $flags = 0, ?string $documentUri = null): static { return __all_internal_dispatch('XMLReader::fromStream', $stream, $encoding, $flags, $documentUri); }
    public function readInnerXml(): string { return __all_internal_dispatch('XMLReader::readInnerXml', $this); }
    public function readOuterXml(): string { return __all_internal_dispatch('XMLReader::readOuterXml', $this); }
    public function readString(): string { return __all_internal_dispatch('XMLReader::readString', $this); }
    public function setSchema(?string $filename): bool { return __all_internal_dispatch('XMLReader::setSchema', $this, $filename); }
    public function setParserProperty(int $property, bool $value): bool { return __all_internal_dispatch('XMLReader::setParserProperty', $this, $property, $value); }
    public function setRelaxNGSchema(?string $filename): bool { return __all_internal_dispatch('XMLReader::setRelaxNGSchema', $this, $filename); }
    public function setRelaxNGSchemaSource(?string $source): bool { return __all_internal_dispatch('XMLReader::setRelaxNGSchemaSource', $this, $source); }
    public static function XML(string $source, ?string $encoding = null, int $flags = 0) { return __all_internal_dispatch('XMLReader::XML', $source, $encoding, $flags); }
    public static function fromString(string $source, ?string $encoding = null, int $flags = 0): static { return __all_internal_dispatch('XMLReader::fromString', $source, $encoding, $flags); }
    public function expand(?object $baseNode = null) { return __all_internal_dispatch('XMLReader::expand', $this, $baseNode); }
    public function __clone() { __all_internal_dispatch('XMLReader::__clone', $this); }
}
interface DateTimeInterface {
    public const string ATOM = 'Y-m-d\TH:i:sP';
    public const string COOKIE = 'l, d-M-Y H:i:s T';
    public const string ISO8601 = 'Y-m-d\TH:i:sO';
    public const string ISO8601_EXPANDED = 'X-m-d\TH:i:sP';
    public const string RFC822 = 'D, d M y H:i:s O';
    public const string RFC850 = 'l, d-M-y H:i:s T';
    public const string RFC1036 = 'D, d M y H:i:s O';
    public const string RFC1123 = 'D, d M Y H:i:s O';
    public const string RFC7231 = 'D, d M Y H:i:s \G\M\T';
    public const string RFC2822 = 'D, d M Y H:i:s O';
    public const string RFC3339 = 'Y-m-d\TH:i:sP';
    public const string RFC3339_EXTENDED = 'Y-m-d\TH:i:s.vP';
    public const string RSS = 'D, d M Y H:i:s O';
    public const string W3C = 'Y-m-d\TH:i:sP';
    public function format(string $format): string;
    public function getTimestamp(): int;
    public function getTimezone(): DateTimeZone|false;
    public function getOffset(): int;
    public function diff(DateTimeInterface $targetObject, bool $absolute = false): DateInterval;
}
class DateInterval {
    public int $y = 0;
    public int $m = 0;
    public int $d = 0;
    public int $h = 0;
    public int $i = 0;
    public int $s = 0;
    public float $f = 0.0;
    public int $invert = 0;
    public mixed $days = false;
    public function __construct(string $duration = 'PT0S') { __all_internal_dispatch('DateInterval::__construct', $this, $duration); }
    public function format(string $format): string { return __all_internal_dispatch('DateInterval::format', $this, $format); }
}
class DateTimeZone {
    public const int AFRICA = 1;
    public const int AMERICA = 2;
    public const int ANTARCTICA = 4;
    public const int ARCTIC = 8;
    public const int ASIA = 16;
    public const int ATLANTIC = 32;
    public const int AUSTRALIA = 64;
    public const int EUROPE = 128;
    public const int INDIAN = 256;
    public const int PACIFIC = 512;
    public const int UTC = 1024;
    public const int ALL = 2047;
    public const int ALL_WITH_BC = 4095;
    public const int PER_COUNTRY = 4096;
    public string $timezone = 'UTC';
    public int $timezone_type = 3;
    public function __construct(string $timezone) { __all_internal_dispatch('DateTimeZone::__construct', $this, $timezone); }
    public function getName(): string { return $this->timezone; }
    public function getTransitions(int $timestampBegin = PHP_INT_MIN, int $timestampEnd = 2147483647): array|false { return __all_internal_dispatch('DateTimeZone::getTransitions', $this, $timestampBegin, $timestampEnd); }
    public static function listIdentifiers(int $timezoneGroup = DateTimeZone::ALL, ?string $countryCode = null): array { return __all_internal_dispatch('DateTimeZone::listIdentifiers', $timezoneGroup, $countryCode); }
}
class DateTime implements DateTimeInterface {
    public string $date = '';
    public int $timezone_type = 3;
    public string $timezone = 'UTC';
    public function __construct(string $datetime = 'now', ?DateTimeZone $timezone = null) { __all_internal_dispatch('DateTime::__construct', $this, $datetime, $timezone); }
    public function format(string $format): string { return __all_internal_dispatch('DateTime::format', $this, $format); }
    public function getTimestamp(): int { return __all_internal_dispatch('DateTime::getTimestamp', $this); }
    public function getTimezone(): DateTimeZone|false { return __all_internal_dispatch('DateTime::getTimezone', $this); }
    public function getOffset(): int { return __all_internal_dispatch('DateTime::getOffset', $this); }
    public function diff(DateTimeInterface $targetObject, bool $absolute = false): DateInterval { return __all_internal_dispatch('DateTime::diff', $this, $targetObject, $absolute); }
    public function setTime(int $hour, int $minute, int $second = 0, int $microsecond = 0): DateTime { return __all_internal_dispatch('DateTime::setTime', $this, $hour, $minute, $second, $microsecond); }
    public static function createFromFormat(string $format, string $datetime, ?DateTimeZone $timezone = null): DateTime|false { return __all_internal_dispatch('DateTime::createFromFormat', $format, $datetime, $timezone); }
}
class DateTimeImmutable implements DateTimeInterface {
    public string $date = '';
    public int $timezone_type = 3;
    public string $timezone = 'UTC';
    public function __construct(string $datetime = 'now', ?DateTimeZone $timezone = null) { __all_internal_dispatch('DateTime::__construct', $this, $datetime, $timezone); }
    public function format(string $format): string { return __all_internal_dispatch('DateTime::format', $this, $format); }
    public function getTimestamp(): int { return __all_internal_dispatch('DateTime::getTimestamp', $this); }
    public function getTimezone(): DateTimeZone|false { return __all_internal_dispatch('DateTime::getTimezone', $this); }
    public function getOffset(): int { return __all_internal_dispatch('DateTime::getOffset', $this); }
    public function diff(DateTimeInterface $targetObject, bool $absolute = false): DateInterval { return __all_internal_dispatch('DateTime::diff', $this, $targetObject, $absolute); }
    #[NoDiscard("as DateTimeImmutable::setTimestamp() does not modify the object itself")]
    public function setTimestamp(int $timestamp): DateTimeImmutable { return __all_internal_dispatch('DateTimeImmutable::setTimestamp', $this, $timestamp); }
}
final class FiberError extends Error {
    public function __construct() {
        throw new Error('The "FiberError" class is reserved for internal use and cannot be manually instantiated');
    }
}
final class Fiber {
    public function __construct(callable $callback) { __all_internal_dispatch('Fiber::__construct', $this, $callback); }
    public function start(mixed ...$args): mixed { return __all_internal_dispatch('Fiber::start', $this, $args); }
    public function resume(mixed $value = null): mixed { return __all_internal_dispatch('Fiber::resume', $this, $value); }
    public function throw(Throwable $exception): mixed { return __all_internal_dispatch('Fiber::throw', $this, $exception); }
    public function isStarted(): bool { return __all_internal_dispatch('Fiber::isStarted', $this); }
    public function isSuspended(): bool { return __all_internal_dispatch('Fiber::isSuspended', $this); }
    public function isRunning(): bool { return __all_internal_dispatch('Fiber::isRunning', $this); }
    public function isTerminated(): bool { return __all_internal_dispatch('Fiber::isTerminated', $this); }
    public function getReturn(): mixed { return __all_internal_dispatch('Fiber::getReturn', $this); }
    public static function getCurrent(): ?Fiber { return __all_internal_dispatch('Fiber::getCurrent'); }
    public static function suspend(mixed $value = null): mixed { return __all_internal_dispatch('Fiber::suspend', $value); }
}
interface UnitEnum {
    public static function cases(): array;
}
interface BackedEnum extends UnitEnum {
    public static function from(int|string $value): static;
    public static function tryFrom(int|string $value): ?static;
}
enum PropertyHookType: string {
    case Get = 'get';
    case Set = 'set';
}
enum RoundingMode {
    case HalfAwayFromZero;
    case HalfTowardsZero;
    case HalfEven;
    case HalfOdd;
    case TowardsZero;
    case AwayFromZero;
    case NegativeInfinity;
    case PositiveInfinity;
}
class ReflectionEnum extends ReflectionClass {
    public function __construct(object|string $objectOrClass) { __all_internal_dispatch('ReflectionEnum::__construct', $this, $objectOrClass); }
    public function hasCase(string $name): bool { return __all_internal_dispatch('ReflectionEnum::hasCase', $this, $name); }
    public function getCase(string $name): ReflectionEnumUnitCase { return __all_internal_dispatch('ReflectionEnum::getCase', $this, $name); }
    public function getCases(): array { return __all_internal_dispatch('ReflectionEnum::getCases', $this); }
    public function isBacked(): bool { return __all_internal_dispatch('ReflectionEnum::isBacked', $this); }
    public function getBackingType(): ?ReflectionNamedType { return __all_internal_dispatch('ReflectionEnum::getBackingType', $this); }
}
class ReflectionEnumUnitCase extends ReflectionClassConstant {
    public function __construct(object|string $class, string $constant) { __all_internal_dispatch('ReflectionEnumUnitCase::__construct', $this, $class, $constant); }
    public function getEnum(): ReflectionEnum { return __all_internal_dispatch('ReflectionEnumUnitCase::getEnum', $this); }
}
class ReflectionEnumBackedCase extends ReflectionEnumUnitCase {
    public function getBackingValue(): int|string { return __all_internal_dispatch('ReflectionEnumBackedCase::getBackingValue', $this); }
}
class SplObjectStorage implements Countable, Iterator, ArrayAccess {
    public function attach(object $object, mixed $info = null): void { __all_internal_dispatch('SplObjectStorage::attach', $this, $object, $info); }
    public function detach(object $object): void { __all_internal_dispatch('SplObjectStorage::detach', $this, $object); }
    public function contains(object $object): bool { return __all_internal_dispatch('SplObjectStorage::contains', $this, $object); }
    public function count(): int { return __all_internal_dispatch('SplObjectStorage::count', $this); }
    public function current(): object { return __all_internal_dispatch('SplObjectStorage::current', $this); }
    public function key(): mixed { return __all_internal_dispatch('SplObjectStorage::key', $this); }
    public function next(): void { __all_internal_dispatch('SplObjectStorage::next', $this); }
    public function rewind(): void { __all_internal_dispatch('SplObjectStorage::rewind', $this); }
    public function valid(): bool { return __all_internal_dispatch('SplObjectStorage::valid', $this); }
    public function offsetExists($object): bool { return __all_internal_dispatch('SplObjectStorage::contains', $this, $object); }
    public function offsetGet($object): mixed { return __all_internal_dispatch('SplObjectStorage::offsetGet', $this, $object); }
    public function offsetSet($object, $info = null): void { __all_internal_dispatch('SplObjectStorage::attach', $this, $object, $info); }
    public function offsetUnset($object): void { __all_internal_dispatch('SplObjectStorage::detach', $this, $object); }
    public function getInfo(): mixed { return __all_internal_dispatch('SplObjectStorage::getInfo', $this); }
    public function setInfo(mixed $info): void { __all_internal_dispatch('SplObjectStorage::setInfo', $this, $info); }
    public function __serialize(): array { return __all_internal_dispatch('SplObjectStorage::__serialize', $this); }
    public function __unserialize(array $data): void { __all_internal_dispatch('SplObjectStorage::__unserialize', $this, $data); }
}
class IteratorIterator implements OuterIterator {
    public function __construct(Traversable $iterator, ?string $class = null) { __all_internal_dispatch('IteratorIterator::__construct', $this, $iterator, $class); }
    public function getInnerIterator(): ?Iterator { return __all_internal_dispatch('IteratorIterator::getInnerIterator', $this); }
    public function rewind(): void { __all_internal_dispatch('IteratorIterator::rewind', $this); }
    public function valid(): bool { return __all_internal_dispatch('IteratorIterator::valid', $this); }
    public function current(): mixed { return __all_internal_dispatch('IteratorIterator::current', $this); }
    public function key(): mixed { return __all_internal_dispatch('IteratorIterator::key', $this); }
    public function next(): void { __all_internal_dispatch('IteratorIterator::next', $this); }
}
class InfiniteIterator extends IteratorIterator {
    public function next(): void {
        parent::next();
        if (!$this->valid()) {
            $this->rewind();
        }
    }
}
class LimitIterator extends IteratorIterator {
    private int $offset = 0;
    private int $limit = -1;
    private int $position = 0;
    public function __construct(Iterator $iterator, int $offset = 0, int $limit = -1) {
        if ($offset < 0) {
            throw new ValueError('LimitIterator::__construct(): Argument #2 ($offset) must be greater than or equal to 0');
        }
        if ($limit < -1) {
            throw new ValueError('LimitIterator::__construct(): Argument #3 ($limit) must be greater than or equal to -1');
        }
        parent::__construct($iterator);
        $this->offset = $offset;
        $this->limit = $limit;
    }
    public function rewind(): void {
        parent::rewind();
        $this->position = 0;
        while ($this->position < $this->offset && parent::valid()) {
            parent::next();
            $this->position++;
        }
    }
    public function valid(): bool {
        if ($this->limit >= 0 && $this->position >= ($this->offset + $this->limit)) {
            return false;
        }
        return parent::valid();
    }
    public function next(): void {
        parent::next();
        $this->position++;
    }
    public function getPosition(): int {
        return $this->position;
    }
}
class ReflectionReference {
    private string $id = '';
    private function __construct() {}
    public static function fromArrayElement(array $array, int|string $key): ?ReflectionReference {
        return __all_internal_dispatch('ReflectionReference::fromArrayElement', $array, $key);
    }
    public function getId(): string { return $this->id; }
}
class php_user_filter {
    public string $filtername = '';
    public mixed $params = null;
    public mixed $stream = null;
    public function filter($in, $out, &$consumed, bool $closing): int { return 0; }
    public function onCreate(): bool { return true; }
    public function onClose(): void {}
}
class SplFileInfo {
    private string $pathname;
    public function __construct(string $filename) { $this->pathname = $filename; }
    public function getPathname(): string { return $this->pathname; }
    public function getRealPath(): string|false { return realpath($this->pathname); }
    public function isDir(): bool { return is_dir($this->pathname); }
    public function __toString(): string { return $this->pathname; }
}
class RecursiveDirectoryIterator extends SplFileInfo implements RecursiveIterator {
    public const SKIP_DOTS = 4096;
    private string $dirPath;
    private int $flags;
    private array $entries = [];
    private int $pos = 0;
    public function __construct(string $directory, int $flags = 0) {
        parent::__construct($directory);
        $this->dirPath = $directory;
        $this->flags = $flags;
        $raw = scandir($directory);
        if (is_array($raw)) {
            foreach ($raw as $e) {
                if (($flags & self::SKIP_DOTS) && ($e === '.' || $e === '..')) continue;
                $this->entries[] = rtrim($directory, "\\/") . DIRECTORY_SEPARATOR . $e;
            }
        }
    }
    public function rewind(): void { $this->pos = 0; }
    public function valid(): bool { return isset($this->entries[$this->pos]); }
    public function key(): mixed { return $this->valid() ? $this->entries[$this->pos] : null; }
    public function current(): mixed { return $this->valid() ? new SplFileInfo($this->entries[$this->pos]) : null; }
    public function next(): void { $this->pos++; }
    public function hasChildren(bool $allow_links = false): bool { return $this->valid() && is_dir($this->entries[$this->pos]); }
    public function getChildren(): RecursiveDirectoryIterator { return new RecursiveDirectoryIterator($this->entries[$this->pos], $this->flags); }
}
abstract class FilterIterator extends IteratorIterator {
    public function __construct(Iterator $iterator) {
        parent::__construct($iterator);
    }
    abstract public function accept(): bool;
    public function rewind(): void {
        parent::rewind();
        while ($this->valid() && !$this->accept()) {
            parent::next();
        }
    }
    public function next(): void {
        parent::next();
        while ($this->valid() && !$this->accept()) {
            parent::next();
        }
    }
}
class CallbackFilterIterator extends FilterIterator {
    public function __construct(Iterator $iterator, callable $callback) {
        parent::__construct($iterator);
        __all_internal_dispatch('CallbackFilterIterator::__construct', $this, $callback);
    }
    public function accept(): bool {
        return __all_internal_dispatch('CallbackFilterIterator::accept', $this);
    }
}
class RegexIterator extends FilterIterator {
    public const USE_KEY = 1;
    public const INVERT_MATCH = 2;
    public const MATCH = 0;
    public const GET_MATCH = 1;
    public const ALL_MATCHES = 2;
    public const SPLIT = 3;
    public const REPLACE = 4;
    public ?string $replacement = null;
    public function __construct(Iterator $iterator, string $pattern, int $mode = 0, int $flags = 0, int $pregFlags = 0) {
        parent::__construct($iterator);
        __all_internal_dispatch('RegexIterator::__construct', $this, $pattern, $mode, $flags, $pregFlags);
    }
    public function accept(): bool {
        return __all_internal_dispatch('RegexIterator::accept', $this);
    }
}
class RecursiveArrayIterator extends ArrayIterator implements RecursiveIterator {
    public const CHILD_ARRAYS_ONLY = 4;
    public function hasChildren(): bool {
        if (!$this->valid()) { return false; }
        $cur = $this->current();
        return is_array($cur) || (($this->getFlags() & self::CHILD_ARRAYS_ONLY) === 0 && is_object($cur));
    }
    public function getChildren(): ?RecursiveArrayIterator {
        $cur = $this->current();
        return new self($cur, $this->getFlags());
    }
}
class RecursiveIteratorIterator implements OuterIterator {
    public const LEAVES_ONLY = 0;
    public const SELF_FIRST = 1;
    public const CHILD_FIRST = 2;
    public const CATCH_GET_CHILD = 16;
    public function __construct(Traversable $iterator, int $mode = 0, int $flags = 0) { __all_internal_dispatch('RecursiveIteratorIterator::__construct', $this, $iterator, $mode, $flags); }
    public function rewind(): void { __all_internal_dispatch('RecursiveIteratorIterator::rewind', $this); }
    public function valid(): bool { return __all_internal_dispatch('RecursiveIteratorIterator::valid', $this); }
    public function current(): mixed { return __all_internal_dispatch('RecursiveIteratorIterator::current', $this); }
    public function key(): mixed { return __all_internal_dispatch('RecursiveIteratorIterator::key', $this); }
    public function next(): void { __all_internal_dispatch('RecursiveIteratorIterator::next', $this); }
    public function getInnerIterator(): RecursiveIterator { return __all_internal_dispatch('RecursiveIteratorIterator::getInnerIterator', $this); }
    public function getDepth(): int { return __all_internal_dispatch('RecursiveIteratorIterator::getDepth', $this); }
    public function getSubIterator(?int $level = null): ?RecursiveIterator { return __all_internal_dispatch('RecursiveIteratorIterator::getSubIterator', $this, $level); }
}
class SplDoublyLinkedList implements Iterator, Countable, ArrayAccess, Serializable {
    public const IT_MODE_LIFO = 2;
    public const IT_MODE_FIFO = 0;
    public const IT_MODE_DELETE = 1;
    public const IT_MODE_KEEP = 0;
    private int $flags = 0;
    private array $dllist = [];
    public function push(mixed $value): void { __all_internal_dispatch('SplDoublyLinkedList::push', $this, $value); }
    public function pop(): mixed { return __all_internal_dispatch('SplDoublyLinkedList::pop', $this); }
    public function shift(): mixed { return __all_internal_dispatch('SplDoublyLinkedList::shift', $this); }
    public function unshift(mixed $value): void { __all_internal_dispatch('SplDoublyLinkedList::unshift', $this, $value); }
    public function top(): mixed { return __all_internal_dispatch('SplDoublyLinkedList::top', $this); }
    public function bottom(): mixed { return __all_internal_dispatch('SplDoublyLinkedList::bottom', $this); }
    public function count(): int { return __all_internal_dispatch('SplDoublyLinkedList::count', $this); }
    public function isEmpty(): bool { return __all_internal_dispatch('SplDoublyLinkedList::isEmpty', $this); }
    public function setIteratorMode(int $mode): int { return __all_internal_dispatch('SplDoublyLinkedList::setIteratorMode', $this, $mode); }
    public function getIteratorMode(): int { return __all_internal_dispatch('SplDoublyLinkedList::getIteratorMode', $this); }
    public function rewind(): void { __all_internal_dispatch('SplDoublyLinkedList::rewind', $this); }
    public function valid(): bool { return __all_internal_dispatch('SplDoublyLinkedList::valid', $this); }
    public function current(): mixed { return __all_internal_dispatch('SplDoublyLinkedList::current', $this); }
    public function key(): int { return __all_internal_dispatch('SplDoublyLinkedList::key', $this); }
    public function next(): void { __all_internal_dispatch('SplDoublyLinkedList::next', $this); }
    public function offsetExists(mixed $index): bool { return __all_internal_dispatch('SplDoublyLinkedList::offsetExists', $this, $index); }
    public function offsetGet(mixed $index): mixed { return __all_internal_dispatch('SplDoublyLinkedList::offsetGet', $this, $index); }
    public function offsetSet(mixed $index, mixed $value): void { __all_internal_dispatch('SplDoublyLinkedList::offsetSet', $this, $index, $value); }
    public function offsetUnset(mixed $index): void { __all_internal_dispatch('SplDoublyLinkedList::offsetUnset', $this, $index); }
    public function serialize(): string { return __all_internal_dispatch('SplDoublyLinkedList::serialize', $this); }
    public function unserialize(string $data): void { __all_internal_dispatch('SplDoublyLinkedList::unserialize', $this, $data); }
}
class SplStack extends SplDoublyLinkedList {
    public function __construct() {
        $this->setIteratorMode(self::IT_MODE_LIFO | self::IT_MODE_KEEP);
    }
}
class SplFixedArray implements Iterator, ArrayAccess, Countable, JsonSerializable {
    private int $size = 0;
    private array $data = [];
    private int $cursor = 0;
    public function __construct(int $size = 0) {
        if ($size < 0) {
            throw new ValueError('SplFixedArray::__construct(): Argument #1 ($size) must be greater than or equal to 0');
        }
        $this->size = $size;
        $this->data = $size > 0 ? array_fill(0, $size, null) : [];
    }
    public function count(): int { return $this->size; }
    public function getSize(): int { return $this->size; }
    public function setSize(int $size): bool {
        if ($size < 0) {
            throw new ValueError('SplFixedArray::setSize(): Argument #1 ($size) must be greater than or equal to 0');
        }
        if ($size < $this->size) {
            $next = [];
            for ($i = 0; $i < $size; $i++) { $next[$i] = $this->data[$i] ?? null; }
            $this->data = $next;
        } elseif ($size > $this->size) {
            for ($i = $this->size; $i < $size; $i++) { $this->data[$i] = null; }
        }
        $this->size = $size;
        return true;
    }
    public function toArray(): array { return $this->data; }
    public function offsetExists(mixed $index): bool {
        if (!is_int($index) && !(is_string($index) && is_numeric($index))) { return false; }
        $idx = (int)$index;
        return $idx >= 0 && $idx < $this->size && isset($this->data[$idx]);
    }
    public function &offsetGet(mixed $index): mixed {
        if (!is_int($index)) { throw new RuntimeException('Index invalid or out of range'); }
        if ($index < 0 || $index >= $this->size) { throw new RuntimeException('Index invalid or out of range'); }
        return $this->data[$index];
    }
    public function offsetSet(mixed $index, mixed $value): void {
        if ($index === null || !is_int($index) || $index < 0 || $index >= $this->size) {
            throw new RuntimeException('Index invalid or out of range');
        }
        $this->data[$index] = $value;
    }
    public function offsetUnset(mixed $index): void {
        if (!is_int($index) || $index < 0 || $index >= $this->size) {
            throw new RuntimeException('Index invalid or out of range');
        }
        $this->data[$index] = null;
    }
    public function rewind(): void { $this->cursor = 0; }
    public function valid(): bool { return $this->cursor >= 0 && $this->cursor < $this->size; }
    public function current(): mixed { return $this->data[$this->cursor] ?? null; }
    public function key(): int { return $this->cursor; }
    public function next(): void { $this->cursor++; }
    public function jsonSerialize(): array { return $this->data; }
    public static function fromArray(array $array, bool $preserveKeys = true): SplFixedArray {
        if ($preserveKeys) {
            $maxKey = -1;
            foreach ($array as $k => $v) {
                if (!is_int($k) || $k < 0) {
                    throw new InvalidArgumentException('array must contain only positive integer keys');
                }
                if ($k > $maxKey) { $maxKey = $k; }
            }
            $inst = new SplFixedArray($maxKey + 1);
            foreach ($array as $k => $v) {
                $inst->data[$k] = $v;
            }
            return $inst;
        }
        $inst = new SplFixedArray(count($array));
        $idx = 0;
        foreach ($array as $v) {
            $inst->data[$idx++] = $v;
        }
        return $inst;
    }
    public function __wakeup(): void {
        __all_internal_dispatch('SplFixedArray::__wakeup', $this);
    }
    public function __serialize(): array {
        return $this->data;
    }
    public function __unserialize(array $data): void {
        $this->data = [];
        $this->cursor = 0;
        $maxKey = -1;
        foreach ($data as $k => $v) {
            if (!is_int($k) || $k < 0) {
                throw new InvalidArgumentException('array must contain only positive integer keys');
            }
            if ($k > $maxKey) { $maxKey = $k; }
        }
        $size = $maxKey + 1;
        $this->size = $size;
        $this->data = $size > 0 ? array_fill(0, $size, null) : [];
        foreach ($data as $k => $v) {
            $this->data[$k] = $v;
        }
    }
}
class MultipleIterator implements Iterator {
    public const MIT_NEED_ANY = 0;
    public const MIT_NEED_ALL = 1;
    public const MIT_KEYS_NUMERIC = 0;
    public const MIT_KEYS_ASSOC = 2;
    public function __construct(int $flags = self::MIT_NEED_ALL | self::MIT_KEYS_NUMERIC) { __all_internal_dispatch('MultipleIterator::__construct', $this, $flags); }
    public function getFlags(): int { return __all_internal_dispatch('MultipleIterator::getFlags', $this); }
    public function setFlags(int $flags): void { __all_internal_dispatch('MultipleIterator::setFlags', $this, $flags); }
    public function attachIterator(Iterator $iterator, string|int|null $info = null): void { __all_internal_dispatch('MultipleIterator::attachIterator', $this, $iterator, $info); }
    public function detachIterator(Iterator $iterator): void { __all_internal_dispatch('MultipleIterator::detachIterator', $this, $iterator); }
    public function containsIterator(Iterator $iterator): bool { return __all_internal_dispatch('MultipleIterator::containsIterator', $this, $iterator); }
    public function countIterators(): int { return __all_internal_dispatch('MultipleIterator::countIterators', $this); }
    public function rewind(): void { __all_internal_dispatch('MultipleIterator::rewind', $this); }
    public function valid(): bool { return __all_internal_dispatch('MultipleIterator::valid', $this); }
    public function key(): array { return __all_internal_dispatch('MultipleIterator::key', $this); }
    public function current(): array { return __all_internal_dispatch('MultipleIterator::current', $this); }
    public function next(): void { __all_internal_dispatch('MultipleIterator::next', $this); }
}
#[AllowDynamicProperties]
class stdClass {}
class Directory {
    public string $path;
    public mixed $handle;
    public function read(): string|false { return __all_internal_dispatch('Directory::read', $this); }
    public function rewind(): void { __all_internal_dispatch('Directory::rewind', $this); }
    public function close(): void { __all_internal_dispatch('Directory::close', $this); }
}
class PhpToken implements Stringable {
    public int $id;
    public string $text;
    public int $line;
    public int $pos;
    final public function __construct(int $id, string $text, int $line = -1, int $pos = -1) {
        $this->id = $id;
        $this->text = $text;
        $this->line = $line;
        $this->pos = $pos;
    }
    public static function tokenize(string $code, int $flags = 0): array {
        $raw = __all_php_tokenize($code, $flags);
        $out = [];
        foreach ($raw as $t) {
            $out[] = new static($t[0], $t[1], $t[2], $t[3]);
        }
        return $out;
    }
    public function is(mixed $kind): bool {
        if (is_int($kind)) {
            return $this->id === $kind;
        }
        if (is_string($kind)) {
            return $this->text === $kind;
        }
        if (!is_array($kind)) {
            throw new TypeError('PhpToken::is(): Argument #1 ($kind) must be of type string|int|array, ' . get_debug_type($kind) . ' given');
        }
        foreach ($kind as $k) {
            if (is_int($k)) {
                if ($this->id === $k) {
                    return true;
                }
            } elseif (is_string($k)) {
                if ($this->text === $k) {
                    return true;
                }
            } else {
                throw new TypeError('PhpToken::is(): Argument #1 ($kind) must only have elements of type string|int, ' . get_debug_type($k) . ' given');
            }
        }
        return false;
    }
    public function isIgnorable(): bool {
        return $this->id === 397 || $this->id === 392 || $this->id === 393 || $this->id === 394;
    }
    public function getTokenName(): ?string {
        if ($this->id >= 0 && $this->id < 256) {
            return chr($this->id);
        }
        $n = token_name($this->id);
        return $n === 'UNKNOWN' ? null : $n;
    }
    public function __toString(): string {
        return $this->text;
    }
}
final class HashContext {
    private function __construct() {}
    public function __serialize(): array {
        return __all_internal_dispatch('HashContext::__serialize', $this);
    }
    public function __unserialize(array $data): void {
        __all_internal_dispatch('HashContext::__unserialize', $this, $data);
    }
    public function __debugInfo(): array {
        return __all_internal_dispatch('HashContext::__debugInfo', $this);
    }
}
final readonly class BcMath\Number implements Stringable {
    public string $value;
    public int $scale;
    public function __construct(string|int $num) {
        __all_internal_dispatch('BcMath\Number::__construct', $this, $num);
    }
    public function add(BcMath\Number|string|int $num, ?int $scale = null): BcMath\Number {
        return __all_internal_dispatch('BcMath\Number::add', $this, $num, $scale);
    }
    public function sub(BcMath\Number|string|int $num, ?int $scale = null): BcMath\Number {
        return __all_internal_dispatch('BcMath\Number::sub', $this, $num, $scale);
    }
    public function mul(BcMath\Number|string|int $num, ?int $scale = null): BcMath\Number {
        return __all_internal_dispatch('BcMath\Number::mul', $this, $num, $scale);
    }
    public function div(BcMath\Number|string|int $num, ?int $scale = null): BcMath\Number {
        return __all_internal_dispatch('BcMath\Number::div', $this, $num, $scale);
    }
    public function mod(BcMath\Number|string|int $num, ?int $scale = null): BcMath\Number {
        return __all_internal_dispatch('BcMath\Number::mod', $this, $num, $scale);
    }
    public function divmod(BcMath\Number|string|int $num, ?int $scale = null): array {
        return __all_internal_dispatch('BcMath\Number::divmod', $this, $num, $scale);
    }
    public function powmod(BcMath\Number|string|int $exponent, BcMath\Number|string|int $modulus, ?int $scale = null): BcMath\Number {
        return __all_internal_dispatch('BcMath\Number::powmod', $this, $exponent, $modulus, $scale);
    }
    public function pow(BcMath\Number|string|int $exponent, ?int $scale = null): BcMath\Number {
        return __all_internal_dispatch('BcMath\Number::pow', $this, $exponent, $scale);
    }
    public function sqrt(?int $scale = null): BcMath\Number {
        return __all_internal_dispatch('BcMath\Number::sqrt', $this, $scale);
    }
    public function floor(): BcMath\Number {
        return __all_internal_dispatch('BcMath\Number::floor', $this);
    }
    public function ceil(): BcMath\Number {
        return __all_internal_dispatch('BcMath\Number::ceil', $this);
    }
    public function round(int $precision = 0, RoundingMode $mode = RoundingMode::HalfAwayFromZero): BcMath\Number {
        return __all_internal_dispatch('BcMath\Number::round', $this, $precision, $mode);
    }
    public function compare(BcMath\Number|string|int $num, ?int $scale = null): int {
        return __all_internal_dispatch('BcMath\Number::compare', $this, $num, $scale);
    }
    public function __toString(): string {
        return __all_internal_dispatch('BcMath\Number::__toString', $this);
    }
    public function __serialize(): array {
        return __all_internal_dispatch('BcMath\Number::__serialize', $this);
    }
    public function __unserialize(array $data): void {
        __all_internal_dispatch('BcMath\Number::__unserialize', $this, $data);
    }
}
final class GMP {
    public function __construct(string|int $num = 0, int $base = 0) {
        __all_internal_dispatch('GMP::__construct', $this, $num, $base);
    }
    public function __serialize(): array {
        return __all_internal_dispatch('GMP::__serialize', $this);
    }
    public function __unserialize(array $data): void {
        __all_internal_dispatch('GMP::__unserialize', $this, $data);
    }
}
class ZipArchive implements Countable {
    public const int CREATE = 1;
    public const int EXCL = 2;
    public const int CHECKCONS = 4;
    public const int OVERWRITE = 8;
    public const int RDONLY = 16;

    public const int FL_NOCASE = 1;
    public const int FL_NODIR = 2;
    public const int FL_COMPRESSED = 4;
    public const int FL_UNCHANGED = 8;
    public const int FL_RECOMPRESS = 16;
    public const int FL_ENCRYPTED = 32;
    public const int FL_ENC_GUESS = 0;
    public const int FL_ENC_RAW = 64;
    public const int FL_ENC_STRICT = 128;
    public const int FL_LOCAL = 256;
    public const int FL_CENTRAL = 512;
    public const int FL_ENC_UTF_8 = 2048;
    public const int FL_ENC_CP437 = 4096;
    public const int FL_OVERWRITE = 8192;
    public const int FL_OPEN_FILE_NOW = 1073741824;

    public const int LENGTH_TO_END = 0;
    public const int LENGTH_UNCHECKED = -2;

    public const int AFL_RDONLY = 2;
    public const int AFL_IS_TORRENTZIP = 4;
    public const int AFL_WANT_TORRENTZIP = 8;
    public const int AFL_CREATE_OR_KEEP_FILE_FOR_EMPTY_ARCHIVE = 16;

    public const int CM_DEFAULT = -1;
    public const int CM_STORE = 0;
    public const int CM_SHRINK = 1;
    public const int CM_REDUCE_1 = 2;
    public const int CM_REDUCE_2 = 3;
    public const int CM_REDUCE_3 = 4;
    public const int CM_REDUCE_4 = 5;
    public const int CM_IMPLODE = 6;
    public const int CM_PKWARE_IMPLODE = 10;
    public const int CM_DEFLATE = 8;
    public const int CM_DEFLATE64 = 9;
    public const int CM_BZIP2 = 12;
    public const int CM_LZMA = 14;
    public const int CM_TERSE = 18;
    public const int CM_LZ77 = 19;
    public const int CM_LZMA2 = 33;
    public const int CM_ZSTD = 93;
    public const int CM_XZ = 95;
    public const int CM_JPEG = 96;
    public const int CM_WAVPACK = 97;
    public const int CM_PPMD = 98;

    public const int EM_NONE = 0;
    public const int EM_TRAD_PKWARE = 1;
    public const int EM_AES_128 = 257;
    public const int EM_AES_192 = 258;
    public const int EM_AES_256 = 259;
    public const int EM_UNKNOWN = 65535;

    public const int OPSYS_DOS = 0;
    public const int OPSYS_AMIGA = 1;
    public const int OPSYS_OPENVMS = 2;
    public const int OPSYS_UNIX = 3;
    public const int OPSYS_VM_CMS = 4;
    public const int OPSYS_ATARI_ST = 5;
    public const int OPSYS_OS_2 = 6;
    public const int OPSYS_MACINTOSH = 7;
    public const int OPSYS_Z_SYSTEM = 8;
    public const int OPSYS_CPM = 9;
    public const int OPSYS_WINDOWS_NTFS = 10;
    public const int OPSYS_MVS = 11;
    public const int OPSYS_VSE = 12;
    public const int OPSYS_ACORN_RISC = 13;
    public const int OPSYS_VFAT = 14;
    public const int OPSYS_ALTERNATE_MVS = 15;
    public const int OPSYS_BEOS = 16;
    public const int OPSYS_TANDEM = 17;
    public const int OPSYS_OS_400 = 18;
    public const int OPSYS_OS_X = 19;
    public const int OPSYS_DEFAULT = 3;

    public const int ER_OK = 0;
    public const int ER_MULTIDISK = 1;
    public const int ER_RENAME = 2;
    public const int ER_CLOSE = 3;
    public const int ER_SEEK = 4;
    public const int ER_READ = 5;
    public const int ER_WRITE = 6;
    public const int ER_CRC = 7;
    public const int ER_ZIPCLOSED = 8;
    public const int ER_NOENT = 9;
    public const int ER_EXISTS = 10;
    public const int ER_OPEN = 11;
    public const int ER_TMPOPEN = 12;
    public const int ER_ZLIB = 13;
    public const int ER_MEMORY = 14;
    public const int ER_CHANGED = 15;
    public const int ER_COMPNOTSUPP = 16;
    public const int ER_EOF = 17;
    public const int ER_INVAL = 18;
    public const int ER_NOZIP = 19;
    public const int ER_INTERNAL = 20;
    public const int ER_INCONS = 21;
    public const int ER_REMOVE = 22;
    public const int ER_DELETED = 23;
    public const int ER_ENCRNOTSUPP = 24;
    public const int ER_RDONLY = 25;
    public const int ER_NOPASSWD = 26;
    public const int ER_WRONGPASSWD = 27;
    public const int ER_OPNOTSUPP = 28;
    public const int ER_INUSE = 29;
    public const int ER_TELL = 30;
    public const int ER_COMPRESSED_DATA = 31;
    public const int ER_CANCELLED = 32;
    public const int ER_DATA_LENGTH = 33;
    public const int ER_NOT_ALLOWED = 34;

    public const string LIBZIP_VERSION = '1.11.2';

    public int $lastId {
        get => __all_internal_dispatch('ZipArchive::getProp', $this, 'lastId');
        set => __all_internal_dispatch('ZipArchive::setPropError', $this, 'lastId');
    }
    public int $status {
        get => __all_internal_dispatch('ZipArchive::getProp', $this, 'status');
        set => __all_internal_dispatch('ZipArchive::setPropError', $this, 'status');
    }
    public int $statusSys {
        get => __all_internal_dispatch('ZipArchive::getProp', $this, 'statusSys');
        set => __all_internal_dispatch('ZipArchive::setPropError', $this, 'statusSys');
    }
    public int $numFiles {
        get => __all_internal_dispatch('ZipArchive::getProp', $this, 'numFiles');
        set => __all_internal_dispatch('ZipArchive::setPropError', $this, 'numFiles');
    }
    public string $filename {
        get => __all_internal_dispatch('ZipArchive::getProp', $this, 'filename');
        set => __all_internal_dispatch('ZipArchive::setPropError', $this, 'filename');
    }
    public string $comment {
        get => __all_internal_dispatch('ZipArchive::getProp', $this, 'comment');
        set => __all_internal_dispatch('ZipArchive::setPropError', $this, 'comment');
    }

    public function __destruct() {
        __all_internal_dispatch('ZipArchive::closeOnDestroy', $this);
    }
    public function open(string $filename, int $flags = 0): bool|int {
        return __all_internal_dispatch('ZipArchive::open', $this, $filename, $flags);
    }
    public function setPassword(string $password): bool {
        return __all_internal_dispatch('ZipArchive::setPassword', $this, $password);
    }
    public function close(): bool {
        return __all_internal_dispatch('ZipArchive::close', $this);
    }
    public function clearError(): void {
        __all_internal_dispatch('ZipArchive::clearError', $this);
    }
    public function getStatusString(): string {
        return __all_internal_dispatch('ZipArchive::getStatusString', $this);
    }
    public function addEmptyDir(string $dirname, int $flags = 0): bool {
        return __all_internal_dispatch('ZipArchive::addEmptyDir', $this, $dirname, $flags);
    }
    public function addGlob(string $pattern, int $flags = 0, array $options = []): array|false {
        return __all_internal_dispatch('ZipArchive::addGlob', $this, $pattern, $flags, $options);
    }
    public function addPattern(string $pattern, string $path = '.', array $options = []): array|false {
        return __all_internal_dispatch('ZipArchive::addPattern', $this, $pattern, $path, $options);
    }
    public function addFile(string $filepath, string $entryname = '', int $start = 0, int $length = 0, int $flags = 8192): bool {
        return __all_internal_dispatch('ZipArchive::addFile', $this, $filepath, $entryname, $start, $length, $flags);
    }
    public function replaceFile(string $filepath, int $index, int $start = 0, int $length = 0, int $flags = 0): bool {
        return __all_internal_dispatch('ZipArchive::replaceFile', $this, $filepath, $index, $start, $length, $flags);
    }
    public function addFromString(string $name, string $content, int $flags = 8192): bool {
        return __all_internal_dispatch('ZipArchive::addFromString', $this, $name, $content, $flags);
    }
    public function renameIndex(int $index, string $new_name): bool {
        return __all_internal_dispatch('ZipArchive::renameIndex', $this, $index, $new_name);
    }
    public function renameName(string $name, string $new_name): bool {
        return __all_internal_dispatch('ZipArchive::renameName', $this, $name, $new_name);
    }
    public function setArchiveComment(string $comment): bool {
        return __all_internal_dispatch('ZipArchive::setArchiveComment', $this, $comment);
    }
    public function getArchiveComment(int $flags = 0): string|false {
        return __all_internal_dispatch('ZipArchive::getArchiveComment', $this, $flags);
    }
    public function setArchiveFlag(int $flag, int $value): bool {
        return __all_internal_dispatch('ZipArchive::setArchiveFlag', $this, $flag, $value);
    }
    public function getArchiveFlag(int $flag, int $flags = 0): int {
        return __all_internal_dispatch('ZipArchive::getArchiveFlag', $this, $flag, $flags);
    }
    public function setCommentIndex(int $index, string $comment): bool {
        return __all_internal_dispatch('ZipArchive::setCommentIndex', $this, $index, $comment);
    }
    public function setCommentName(string $name, string $comment): bool {
        return __all_internal_dispatch('ZipArchive::setCommentName', $this, $name, $comment);
    }
    public function setMtimeIndex(int $index, int $timestamp, int $flags = 0): bool {
        return __all_internal_dispatch('ZipArchive::setMtimeIndex', $this, $index, $timestamp, $flags);
    }
    public function setMtimeName(string $name, int $timestamp, int $flags = 0): bool {
        return __all_internal_dispatch('ZipArchive::setMtimeName', $this, $name, $timestamp, $flags);
    }
    public function getCommentIndex(int $index, int $flags = 0): string|false {
        return __all_internal_dispatch('ZipArchive::getCommentIndex', $this, $index, $flags);
    }
    public function getCommentName(string $name, int $flags = 0): string|false {
        return __all_internal_dispatch('ZipArchive::getCommentName', $this, $name, $flags);
    }
    public function deleteIndex(int $index): bool {
        return __all_internal_dispatch('ZipArchive::deleteIndex', $this, $index);
    }
    public function deleteName(string $name): bool {
        return __all_internal_dispatch('ZipArchive::deleteName', $this, $name);
    }
    public function statName(string $name, int $flags = 0): array|false {
        return __all_internal_dispatch('ZipArchive::statName', $this, $name, $flags);
    }
    public function statIndex(int $index, int $flags = 0): array|false {
        return __all_internal_dispatch('ZipArchive::statIndex', $this, $index, $flags);
    }
    public function locateName(string $name, int $flags = 0): int|false {
        return __all_internal_dispatch('ZipArchive::locateName', $this, $name, $flags);
    }
    public function getNameIndex(int $index, int $flags = 0): string|false {
        return __all_internal_dispatch('ZipArchive::getNameIndex', $this, $index, $flags);
    }
    public function unchangeArchive(): bool {
        return __all_internal_dispatch('ZipArchive::unchangeArchive', $this);
    }
    public function unchangeAll(): bool {
        return __all_internal_dispatch('ZipArchive::unchangeAll', $this);
    }
    public function unchangeIndex(int $index): bool {
        return __all_internal_dispatch('ZipArchive::unchangeIndex', $this, $index);
    }
    public function unchangeName(string $name): bool {
        return __all_internal_dispatch('ZipArchive::unchangeName', $this, $name);
    }
    public function extractTo(string $pathto, array|string|null $files = null): bool {
        return __all_internal_dispatch('ZipArchive::extractTo', $this, $pathto, $files);
    }
    public function getFromName(string $name, int $len = 0, int $flags = 0): string|false {
        return __all_internal_dispatch('ZipArchive::getFromName', $this, $name, $len, $flags);
    }
    public function getFromIndex(int $index, int $len = 0, int $flags = 0): string|false {
        return __all_internal_dispatch('ZipArchive::getFromIndex', $this, $index, $len, $flags);
    }
    public function setExternalAttributesName(string $name, int $opsys, int $attr, int $flags = 0): bool {
        return __all_internal_dispatch('ZipArchive::setExternalAttributesName', $this, $name, $opsys, $attr, $flags);
    }
    public function setExternalAttributesIndex(int $index, int $opsys, int $attr, int $flags = 0): bool {
        return __all_internal_dispatch('ZipArchive::setExternalAttributesIndex', $this, $index, $opsys, $attr, $flags);
    }
    public function getExternalAttributesName(string $name, &$opsys, &$attr, int $flags = 0): bool {
        $res = __all_internal_dispatch('ZipArchive::getExternalAttributesName', $this, $name, $flags);
        if ($res === false) { return false; }
        $opsys = $res[0];
        $attr = $res[1];
        return true;
    }
    public function getExternalAttributesIndex(int $index, &$opsys, &$attr, int $flags = 0): bool {
        $res = __all_internal_dispatch('ZipArchive::getExternalAttributesIndex', $this, $index, $flags);
        if ($res === false) { return false; }
        $opsys = $res[0];
        $attr = $res[1];
        return true;
    }
    public function setCompressionName(string $name, int $method, int $compflags = 0): bool {
        return __all_internal_dispatch('ZipArchive::setCompressionName', $this, $name, $method, $compflags);
    }
    public function setCompressionIndex(int $index, int $method, int $compflags = 0): bool {
        return __all_internal_dispatch('ZipArchive::setCompressionIndex', $this, $index, $method, $compflags);
    }
    public function setEncryptionName(string $name, int $method, ?string $password = null): bool {
        return __all_internal_dispatch('ZipArchive::setEncryptionName', $this, $name, $method, $password);
    }
    public function setEncryptionIndex(int $index, int $method, ?string $password = null): bool {
        return __all_internal_dispatch('ZipArchive::setEncryptionIndex', $this, $index, $method, $password);
    }
    public function registerProgressCallback(float $rate, callable $callback): bool {
        return __all_internal_dispatch('ZipArchive::registerProgressCallback', $this, $rate, $callback);
    }
    public function registerCancelCallback(callable $callback): bool {
        return __all_internal_dispatch('ZipArchive::registerCancelCallback', $this, $callback);
    }
    public function getStreamIndex(int $index, int $flags = 0) {
        return __all_internal_dispatch('ZipArchive::getStreamIndex', $this, $index, $flags);
    }
    public function getStreamName(string $name, int $flags = 0) {
        return __all_internal_dispatch('ZipArchive::getStreamName', $this, $name, $flags);
    }
    public function getStream(string $name) {
        return __all_internal_dispatch('ZipArchive::getStreamName', $this, $name, 0);
    }
    public function count(): int {
        return __all_internal_dispatch('ZipArchive::count', $this);
    }
    public static function isCompressionMethodSupported(int $method, bool $enc = true): bool {
        return __all_internal_dispatch('ZipArchive::isCompressionMethodSupported', $method, $enc);
    }
    public static function isEncryptionMethodSupported(int $method, bool $enc = true): bool {
        return __all_internal_dispatch('ZipArchive::isEncryptionMethodSupported', $method, $enc);
    }
}
class SimpleXMLElement implements Countable, RecursiveIterator {
    public function __construct(string $data, int $options = 0, bool $dataIsURL = false, string $namespaceOrPrefix = '', bool $isPrefix = false) {
        __all_internal_dispatch('SimpleXMLElement::__construct', $this, $data, $options, $dataIsURL, $namespaceOrPrefix, $isPrefix);
    }
    public function xpath(string $expression): array|false|null {
        return __all_internal_dispatch('SimpleXMLElement::xpath', $this, $expression);
    }
    public function registerXPathNamespace(string $prefix, string $namespace): bool {
        return __all_internal_dispatch('SimpleXMLElement::registerXPathNamespace', $this, $prefix, $namespace);
    }
    public function asXML(?string $filename = null): string|bool {
        return __all_internal_dispatch('SimpleXMLElement::asXML', $this, $filename);
    }
    public function saveXML(?string $filename = null): string|bool {
        return __all_internal_dispatch('SimpleXMLElement::asXML', $this, $filename);
    }
    public function getNamespaces(bool $recursive = false): array {
        return __all_internal_dispatch('SimpleXMLElement::getNamespaces', $this, $recursive);
    }
    public function getDocNamespaces(bool $recursive = false, bool $fromRoot = true): array|false {
        return __all_internal_dispatch('SimpleXMLElement::getDocNamespaces', $this, $recursive, $fromRoot);
    }
    public function children(?string $namespaceOrPrefix = null, bool $isPrefix = false): ?SimpleXMLElement {
        return __all_internal_dispatch('SimpleXMLElement::children', $this, $namespaceOrPrefix, $isPrefix);
    }
    public function attributes(?string $namespaceOrPrefix = null, bool $isPrefix = false): ?SimpleXMLElement {
        return __all_internal_dispatch('SimpleXMLElement::attributes', $this, $namespaceOrPrefix, $isPrefix);
    }
    public function addChild(string $qualifiedName, ?string $value = null, ?string $namespace = null): ?SimpleXMLElement {
        return __all_internal_dispatch('SimpleXMLElement::addChild', $this, $qualifiedName, $value, $namespace);
    }
    public function addAttribute(string $qualifiedName, string $value, ?string $namespace = null): void {
        __all_internal_dispatch('SimpleXMLElement::addAttribute', $this, $qualifiedName, $value, $namespace);
    }
    public function getName(): string {
        return __all_internal_dispatch('SimpleXMLElement::getName', $this);
    }
    #[ReturnTypeWillChange]
    public function __toString() {
        return __all_internal_dispatch('SimpleXMLElement::__toString', $this);
    }
    public function count(): int {
        return __all_internal_dispatch('SimpleXMLElement::count', $this);
    }
    public function rewind(): void {
        __all_internal_dispatch('SimpleXMLElement::rewind', $this);
    }
    public function valid(): bool {
        return __all_internal_dispatch('SimpleXMLElement::valid', $this);
    }
    public function current(): ?SimpleXMLElement {
        return __all_internal_dispatch('SimpleXMLElement::current', $this);
    }
    public function key(): string {
        return __all_internal_dispatch('SimpleXMLElement::key', $this);
    }
    public function next(): void {
        __all_internal_dispatch('SimpleXMLElement::next', $this);
    }
    public function hasChildren(): bool {
        return __all_internal_dispatch('SimpleXMLElement::hasChildren', $this);
    }
    public function getChildren(): ?SimpleXMLElement {
        return __all_internal_dispatch('SimpleXMLElement::getChildren', $this);
    }
}
class SimpleXMLIterator extends SimpleXMLElement {
}
class SQLite3Exception extends Exception {
}
class SQLite3 {
    public const int OK = 0;
    public const int DENY = 1;
    public const int IGNORE = 2;
    public const int CREATE_INDEX = 1;
    public const int CREATE_TABLE = 2;
    public const int CREATE_TEMP_INDEX = 3;
    public const int CREATE_TEMP_TABLE = 4;
    public const int CREATE_TEMP_TRIGGER = 5;
    public const int CREATE_TEMP_VIEW = 6;
    public const int CREATE_TRIGGER = 7;
    public const int CREATE_VIEW = 8;
    public const int DELETE = 9;
    public const int DROP_INDEX = 10;
    public const int DROP_TABLE = 11;
    public const int DROP_TEMP_INDEX = 12;
    public const int DROP_TEMP_TABLE = 13;
    public const int DROP_TEMP_TRIGGER = 14;
    public const int DROP_TEMP_VIEW = 15;
    public const int DROP_TRIGGER = 16;
    public const int DROP_VIEW = 17;
    public const int INSERT = 18;
    public const int PRAGMA = 19;
    public const int READ = 20;
    public const int SELECT = 21;
    public const int TRANSACTION = 22;
    public const int UPDATE = 23;
    public const int ATTACH = 24;
    public const int DETACH = 25;
    public const int ALTER_TABLE = 26;
    public const int REINDEX = 27;
    public const int ANALYZE = 28;
    public const int CREATE_VTABLE = 29;
    public const int DROP_VTABLE = 30;
    public const int FUNCTION = 31;
    public const int SAVEPOINT = 32;
    public const int RECURSIVE = 33;
    public const int COPY = 0;
    public function __construct(string $filename, int $flags = 6, string $encryptionKey = '') {
        __all_internal_dispatch('SQLite3::__construct', $this, $filename, $flags, $encryptionKey);
    }
    public function open(string $filename, int $flags = 6, string $encryptionKey = ''): void {
        __all_internal_dispatch('SQLite3::open', $this, $filename, $flags, $encryptionKey);
    }
    public function close(): bool {
        return __all_internal_dispatch('SQLite3::close', $this);
    }
    public static function version(): array {
        return __all_internal_dispatch('SQLite3::version');
    }
    public function lastInsertRowID(): int {
        return __all_internal_dispatch('SQLite3::lastInsertRowID', $this);
    }
    public function lastErrorCode(): int {
        return __all_internal_dispatch('SQLite3::lastErrorCode', $this);
    }
    public function lastExtendedErrorCode(): int {
        return __all_internal_dispatch('SQLite3::lastExtendedErrorCode', $this);
    }
    public function lastErrorMsg(): string {
        return __all_internal_dispatch('SQLite3::lastErrorMsg', $this);
    }
    public function changes(): int {
        return __all_internal_dispatch('SQLite3::changes', $this);
    }
    public function busyTimeout(int $milliseconds): bool {
        return __all_internal_dispatch('SQLite3::busyTimeout', $this, $milliseconds);
    }
    public function loadExtension(string $name): bool {
        return __all_internal_dispatch('SQLite3::loadExtension', $this, $name);
    }
    public function backup(SQLite3 $destination, string $sourceDatabase = 'main', string $destinationDatabase = 'main'): bool {
        return __all_internal_dispatch('SQLite3::backup', $this, $destination, $sourceDatabase, $destinationDatabase);
    }
    public static function escapeString(string $string): string {
        return __all_internal_dispatch('SQLite3::escapeString', $string);
    }
    public function prepare(string $query): SQLite3Stmt|false {
        return __all_internal_dispatch('SQLite3::prepare', $this, $query);
    }
    public function exec(string $query): bool {
        return __all_internal_dispatch('SQLite3::exec', $this, $query);
    }
    public function query(string $query): SQLite3Result|false {
        return __all_internal_dispatch('SQLite3::query', $this, $query);
    }
    public function querySingle(string $query, bool $entireRow = false): mixed {
        return __all_internal_dispatch('SQLite3::querySingle', $this, $query, $entireRow);
    }
    public function createFunction(string $name, callable $callback, int $argCount = -1, int $flags = 0): bool {
        return __all_internal_dispatch('SQLite3::createFunction', $this, $name, $callback, $argCount, $flags);
    }
    public function createAggregate(string $name, callable $stepCallback, callable $finalCallback, int $argCount = -1): bool {
        return __all_internal_dispatch('SQLite3::createAggregate', $this, $name, $stepCallback, $finalCallback, $argCount);
    }
    public function createCollation(string $name, callable $callback): bool {
        if (func_num_args() !== 2) {
            throw new ArgumentCountError('SQLite3::createCollation() expects exactly 2 arguments, ' . func_num_args() . ' given');
        }
        return __all_internal_dispatch('SQLite3::createCollation', $this, $name, $callback);
    }
    public function openBlob(string $table, string $column, int $rowid, string $database = 'main', int $flags = 1) {
        return __all_internal_dispatch('SQLite3::openBlob', $this, $table, $column, $rowid, $database, $flags);
    }
    public function enableExceptions(bool $enable = false): bool {
        return __all_internal_dispatch('SQLite3::enableExceptions', $this, $enable);
    }
    public function enableExtendedResultCodes(bool $enable = true): bool {
        return __all_internal_dispatch('SQLite3::enableExtendedResultCodes', $this, $enable);
    }
    public function setAuthorizer(?callable $callback): bool {
        return __all_internal_dispatch('SQLite3::setAuthorizer', $this, $callback);
    }
}
class SQLite3Stmt {
    public const int EXPLAIN_MODE_PREPARED = 0;
    public const int EXPLAIN_MODE_EXPLAIN = 1;
    public const int EXPLAIN_MODE_EXPLAIN_QUERY_PLAN = 2;
    private function __construct() {}
    public function bindParam(string|int $param, mixed &$var, int $type = 3): bool {
        return __all_internal_dispatch('SQLite3Stmt::bindParam', $this, $param, $type, $var, func_num_args() >= 3);
    }
    public function bindValue(string|int $param, mixed $value, int $type = 3): bool {
        return __all_internal_dispatch('SQLite3Stmt::bindValue', $this, $param, $value, $type, func_num_args() >= 3);
    }
    public function clear(): bool {
        return __all_internal_dispatch('SQLite3Stmt::clear', $this);
    }
    public function close(): bool {
        return __all_internal_dispatch('SQLite3Stmt::close', $this);
    }
    public function execute(): SQLite3Result|false {
        return __all_internal_dispatch('SQLite3Stmt::execute', $this);
    }
    public function getSQL(bool $expand = false): string|false {
        return __all_internal_dispatch('SQLite3Stmt::getSQL', $this, $expand);
    }
    public function paramCount(): int {
        return __all_internal_dispatch('SQLite3Stmt::paramCount', $this);
    }
    public function readOnly(): bool {
        return __all_internal_dispatch('SQLite3Stmt::readOnly', $this);
    }
    public function reset(): bool {
        return __all_internal_dispatch('SQLite3Stmt::reset', $this);
    }
    public function setExplainMode(int $mode): bool {
        return __all_internal_dispatch('SQLite3Stmt::setExplainMode', $this, $mode);
    }
    public function setExplain(int $mode): bool {
        return __all_internal_dispatch('SQLite3Stmt::setExplain', $this, $mode);
    }
    public function explain(): int {
        return __all_internal_dispatch('SQLite3Stmt::explain', $this);
    }
    public function busy(): bool {
        return __all_internal_dispatch('SQLite3Stmt::busy', $this);
    }
}
class SQLite3Result {
    private function __construct() {}
    public function numColumns(): int {
        return __all_internal_dispatch('SQLite3Result::numColumns', $this);
    }
    public function columnName(int $column): string|false {
        return __all_internal_dispatch('SQLite3Result::columnName', $this, $column);
    }
    public function columnType(int $column): int|false {
        return __all_internal_dispatch('SQLite3Result::columnType', $this, $column);
    }
    public function fetchArray(int $mode = 3): array|false {
        return __all_internal_dispatch('SQLite3Result::fetchArray', $this, $mode);
    }
    public function fetchAll(int $mode = 3): array {
        return __all_internal_dispatch('SQLite3Result::fetchAll', $this, $mode);
    }
    public function reset(): bool {
        return __all_internal_dispatch('SQLite3Result::reset', $this);
    }
    public function finalize(): bool {
        return __all_internal_dispatch('SQLite3Result::finalize', $this);
    }
}
class PDOException extends RuntimeException {
    public ?array $errorInfo = null;
}
#[AllowDynamicProperties]
class PDORow implements ArrayAccess {
    public string $queryString = '';
    public function __construct() {
        __all_internal_dispatch('PDORow::__construct', $this);
    }
    public function __get(string $name): mixed {
        return __all_internal_dispatch('PDORow::__get', $this, $name);
    }
    public function __isset(string $name): bool {
        return __all_internal_dispatch('PDORow::__isset', $this, $name);
    }
    public function __set(string $name, mixed $value): void {
        __all_internal_dispatch('PDORow::__set', $this, $name, $value);
    }
    public function __unset(string $name): void {
        __all_internal_dispatch('PDORow::__unset', $this, $name);
    }
    public function offsetExists(mixed $offset): bool {
        return __all_internal_dispatch('PDORow::offsetExists', $this, $offset);
    }
    public function offsetGet(mixed $offset): mixed {
        return __all_internal_dispatch('PDORow::offsetGet', $this, $offset);
    }
    public function offsetSet(mixed $offset, mixed $value): void {
        __all_internal_dispatch('PDORow::offsetSet', $this, $offset, $value);
    }
    public function offsetUnset(mixed $offset): void {
        __all_internal_dispatch('PDORow::offsetUnset', $this, $offset);
    }
}
class PDO {
    public const int PARAM_BOOL = 5;
    public const int PARAM_NULL = 0;
    public const int PARAM_INT = 1;
    public const int PARAM_STR = 2;
    public const int PARAM_LOB = 3;
    public const int PARAM_STMT = 4;
    public const int PARAM_INPUT_OUTPUT = 2147483648;
    public const int PARAM_STR_NATL = 1073741824;
    public const int PARAM_STR_CHAR = 536870912;
    public const int PARAM_EVT_ALLOC = 0;
    public const int PARAM_EVT_FREE = 1;
    public const int PARAM_EVT_EXEC_PRE = 2;
    public const int PARAM_EVT_EXEC_POST = 3;
    public const int PARAM_EVT_FETCH_PRE = 4;
    public const int PARAM_EVT_FETCH_POST = 5;
    public const int PARAM_EVT_NORMALIZE = 6;
    public const int FETCH_DEFAULT = 0;
    public const int FETCH_LAZY = 1;
    public const int FETCH_ASSOC = 2;
    public const int FETCH_NUM = 3;
    public const int FETCH_BOTH = 4;
    public const int FETCH_OBJ = 5;
    public const int FETCH_BOUND = 6;
    public const int FETCH_COLUMN = 7;
    public const int FETCH_CLASS = 8;
    public const int FETCH_INTO = 9;
    public const int FETCH_FUNC = 10;
    public const int FETCH_NAMED = 11;
    public const int FETCH_KEY_PAIR = 12;
    public const int FETCH_GROUP = 65536;
    public const int FETCH_UNIQUE = 196608;
    public const int FETCH_CLASSTYPE = 262144;
    public const int FETCH_SERIALIZE = 524288;
    public const int FETCH_PROPS_LATE = 1048576;
    public const int ATTR_AUTOCOMMIT = 0;
    public const int ATTR_PREFETCH = 1;
    public const int ATTR_TIMEOUT = 2;
    public const int ATTR_ERRMODE = 3;
    public const int ATTR_SERVER_VERSION = 4;
    public const int ATTR_CLIENT_VERSION = 5;
    public const int ATTR_SERVER_INFO = 6;
    public const int ATTR_CONNECTION_STATUS = 7;
    public const int ATTR_CASE = 8;
    public const int ATTR_CURSOR_NAME = 9;
    public const int ATTR_CURSOR = 10;
    public const int ATTR_ORACLE_NULLS = 11;
    public const int ATTR_PERSISTENT = 12;
    public const int ATTR_STATEMENT_CLASS = 13;
    public const int ATTR_FETCH_TABLE_NAMES = 14;
    public const int ATTR_FETCH_CATALOG_NAMES = 15;
    public const int ATTR_DRIVER_NAME = 16;
    public const int ATTR_STRINGIFY_FETCHES = 17;
    public const int ATTR_MAX_COLUMN_LEN = 18;
    public const int ATTR_DEFAULT_FETCH_MODE = 19;
    public const int ATTR_EMULATE_PREPARES = 20;
    public const int ATTR_DEFAULT_STR_PARAM = 21;
    public const int ERRMODE_SILENT = 0;
    public const int ERRMODE_WARNING = 1;
    public const int ERRMODE_EXCEPTION = 2;
    public const int CASE_NATURAL = 0;
    public const int CASE_UPPER = 1;
    public const int CASE_LOWER = 2;
    public const int NULL_NATURAL = 0;
    public const int NULL_EMPTY_STRING = 1;
    public const int NULL_TO_STRING = 2;
    public const string ERR_NONE = '00000';
    public const int FETCH_ORI_NEXT = 0;
    public const int FETCH_ORI_PRIOR = 1;
    public const int FETCH_ORI_FIRST = 2;
    public const int FETCH_ORI_LAST = 3;
    public const int FETCH_ORI_ABS = 4;
    public const int FETCH_ORI_REL = 5;
    public const int CURSOR_FWDONLY = 0;
    public const int CURSOR_SCROLL = 1;
    public const int SQLITE_DETERMINISTIC = 2048;
    public const int SQLITE_ATTR_OPEN_FLAGS = 1000;
    public const int SQLITE_OPEN_READONLY = 1;
    public const int SQLITE_OPEN_READWRITE = 2;
    public const int SQLITE_OPEN_CREATE = 4;
    public const int SQLITE_ATTR_READONLY_STATEMENT = 1001;
    public const int SQLITE_ATTR_EXTENDED_RESULT_CODES = 1002;
    public const int SQLITE_ATTR_BUSY_STATEMENT = 1003;
    public function __construct(string $dsn, ?string $username = null, #[SensitiveParameter] ?string $password = null, ?array $options = null) {
        __all_internal_dispatch('PDO::__construct', $this, $dsn, $username, $password, $options);
    }
    public function __destruct() {
        __all_internal_dispatch('PDO::__destruct', $this);
    }
    public function __clone(): void {
        throw new Error('Trying to clone an uncloneable object of class ' . static::class);
    }
    public function __sleep(): array {
        throw new Exception('Serialization of \'' . static::class . '\' is not allowed');
    }
    public function __wakeup(): void {
        throw new Exception('Unserialization of \'' . static::class . '\' is not allowed');
    }
    public static function connect(string $dsn, ?string $username = null, ?string $password = null, ?array $options = null): static {
        return __all_internal_dispatch('PDO::connect', static::class, $dsn, $username, $password, $options);
    }
    public function beginTransaction(): bool {
        return __all_internal_dispatch('PDO::beginTransaction', $this);
    }
    public function commit(): bool {
        return __all_internal_dispatch('PDO::commit', $this);
    }
    public function rollBack(): bool {
        return __all_internal_dispatch('PDO::rollBack', $this);
    }
    public function inTransaction(): bool {
        return __all_internal_dispatch('PDO::inTransaction', $this);
    }
    public function errorCode(): ?string {
        return __all_internal_dispatch('PDO::errorCode', $this);
    }
    public function errorInfo(): array {
        return __all_internal_dispatch('PDO::errorInfo', $this);
    }
    public function exec(string $statement): int|false {
        return __all_internal_dispatch('PDO::exec', $this, $statement);
    }
    public function getAttribute(int $attribute): mixed {
        return __all_internal_dispatch('PDO::getAttribute', $this, $attribute);
    }
    public function setAttribute(int $attribute, mixed $value): bool {
        return __all_internal_dispatch('PDO::setAttribute', $this, $attribute, $value);
    }
    public static function getAvailableDrivers(): array {
        return __all_internal_dispatch('PDO::getAvailableDrivers');
    }
    public function lastInsertId(?string $name = null): string|false {
        return __all_internal_dispatch('PDO::lastInsertId', $this, $name);
    }
    public function prepare(string $query, array $options = []): PDOStatement|false {
        return __all_internal_dispatch('PDO::prepare', $this, $query, $options);
    }
    public function query(string $query, ?int $fetchMode = null, mixed ...$fetchModeArgs): PDOStatement|false {
        return __all_internal_dispatch('PDO::query', $this, $query, $fetchMode, $fetchModeArgs);
    }
    public function quote(string $string, int $type = 2): string|false {
        return __all_internal_dispatch('PDO::quote', $this, $string, $type);
    }
    public function sqliteCreateFunction(string $function_name, mixed $callback, int $num_args = -1, int $flags = 0): bool {
        return __all_internal_dispatch('PDO::sqliteCreateFunction', $this, $function_name, $callback, $num_args, $flags);
    }
    public function sqliteCreateAggregate(string $function_name, mixed $step_callback, mixed $finalize_callback, int $num_args = -1): bool {
        return __all_internal_dispatch('PDO::sqliteCreateAggregate', $this, $function_name, $step_callback, $finalize_callback, $num_args);
    }
    public function sqliteCreateCollation(string $name, mixed $callback): bool {
        return __all_internal_dispatch('PDO::sqliteCreateCollation', $this, $name, $callback);
    }
    public function sqliteOpenBlob(string $table, string $column, int $rowid, ?string $dbname = 'main', int $flags = 1) {
        return __all_internal_dispatch('PDO::sqliteOpenBlob', $this, $table, $column, $rowid, $dbname, $flags);
    }
}
class Pdo\Sqlite extends PDO {
    public const int DETERMINISTIC = 2048;
    public const int OPEN_READONLY = 1;
    public const int OPEN_READWRITE = 2;
    public const int OPEN_CREATE = 4;
    public const int ATTR_OPEN_FLAGS = 1000;
    public const int ATTR_READONLY_STATEMENT = 1001;
    public const int ATTR_EXTENDED_RESULT_CODES = 1002;
    public const int ATTR_BUSY_STATEMENT = 1003;
    public const int ATTR_EXPLAIN_STATEMENT = 1004;
    public const int ATTR_TRANSACTION_MODE = 1005;
    public const int TRANSACTION_MODE_DEFERRED = 0;
    public const int TRANSACTION_MODE_IMMEDIATE = 1;
    public const int TRANSACTION_MODE_EXCLUSIVE = 2;
    public const int EXPLAIN_MODE_PREPARED = 0;
    public const int EXPLAIN_MODE_EXPLAIN = 1;
    public const int EXPLAIN_MODE_EXPLAIN_QUERY_PLAN = 2;
    public const int OK = 0;
    public const int DENY = 1;
    public const int IGNORE = 2;
    public const int CREATE_INDEX = 1;
    public const int CREATE_TABLE = 2;
    public const int CREATE_TEMP_INDEX = 3;
    public const int CREATE_TEMP_TABLE = 4;
    public const int CREATE_TEMP_TRIGGER = 5;
    public const int CREATE_TEMP_VIEW = 6;
    public const int CREATE_TRIGGER = 7;
    public const int CREATE_VIEW = 8;
    public const int DELETE = 9;
    public const int DROP_INDEX = 10;
    public const int DROP_TABLE = 11;
    public const int DROP_TEMP_INDEX = 12;
    public const int DROP_TEMP_TABLE = 13;
    public const int DROP_TEMP_TRIGGER = 14;
    public const int DROP_TEMP_VIEW = 15;
    public const int DROP_TRIGGER = 16;
    public const int DROP_VIEW = 17;
    public const int INSERT = 18;
    public const int PRAGMA = 19;
    public const int READ = 20;
    public const int SELECT = 21;
    public const int TRANSACTION = 22;
    public const int UPDATE = 23;
    public const int ATTACH = 24;
    public const int DETACH = 25;
    public const int ALTER_TABLE = 26;
    public const int REINDEX = 27;
    public const int ANALYZE = 28;
    public const int CREATE_VTABLE = 29;
    public const int DROP_VTABLE = 30;
    public const int FUNCTION = 31;
    public const int SAVEPOINT = 32;
    public const int RECURSIVE = 33;
    public const int COPY = 0;
    public function createFunction(string $function_name, mixed $callback, int $num_args = -1, int $flags = 0): bool {
        return __all_internal_dispatch('Pdo\Sqlite::createFunction', $this, $function_name, $callback, $num_args, $flags);
    }
    public function createAggregate(string $name, mixed $step, mixed $finalize, int $numArgs = -1): bool {
        return __all_internal_dispatch('Pdo\Sqlite::createAggregate', $this, $name, $step, $finalize, $numArgs);
    }
    public function createCollation(string $name, mixed $callback): bool {
        return __all_internal_dispatch('Pdo\Sqlite::createCollation', $this, $name, $callback);
    }
    public function openBlob(string $table, string $column, int $rowid, ?string $dbname = 'main', int $flags = 1) {
        return __all_internal_dispatch('Pdo\Sqlite::openBlob', $this, $table, $column, $rowid, $dbname, $flags);
    }
    public function loadExtension(string $name): bool {
        return __all_internal_dispatch('Pdo\Sqlite::loadExtension', $this, $name);
    }
    public function setAuthorizer(?callable $callback): bool {
        return __all_internal_dispatch('Pdo\Sqlite::setAuthorizer', $this, $callback);
    }
}
class PDOStatement implements IteratorAggregate {
    public string $queryString;
    public function bindColumn(string|int $column, mixed &$var, int $type = 2, int $maxLength = 0, mixed $driverOptions = null): bool {
        return __all_internal_dispatch('PDOStatement::bindColumn', $this, $column, $type, $var);
    }
    public function bindParam(string|int $param, mixed &$var, int $type = 2, int $maxLength = 0, mixed $driverOptions = null): bool {
        return __all_internal_dispatch('PDOStatement::bindParam', $this, $param, $type, $var);
    }
    public function bindValue(string|int $param, mixed $value, int $type = 2): bool {
        return __all_internal_dispatch('PDOStatement::bindValue', $this, $param, $value, $type);
    }
    public function closeCursor(): bool {
        return __all_internal_dispatch('PDOStatement::closeCursor', $this);
    }
    public function columnCount(): int {
        return __all_internal_dispatch('PDOStatement::columnCount', $this);
    }
    public function debugDumpParams(): ?bool {
        return __all_internal_dispatch('PDOStatement::debugDumpParams', $this);
    }
    public function errorCode(): ?string {
        return __all_internal_dispatch('PDOStatement::errorCode', $this);
    }
    public function errorInfo(): array {
        return __all_internal_dispatch('PDOStatement::errorInfo', $this);
    }
    public function execute(?array $params = null): bool {
        return __all_internal_dispatch('PDOStatement::execute', $this, $params);
    }
    public function fetch(int $mode = 0, int $cursorOrientation = 0, int $cursorOffset = 0): mixed {
        return __all_internal_dispatch('PDOStatement::fetch', $this, $mode, $cursorOrientation, $cursorOffset);
    }
    public function fetchAll(int $mode = 0, mixed ...$args): array {
        return __all_internal_dispatch('PDOStatement::fetchAll', $this, $mode, $args);
    }
    public function fetchColumn(int $column = 0): mixed {
        return __all_internal_dispatch('PDOStatement::fetchColumn', $this, $column);
    }
    public function fetchObject(?string $class = 'stdClass', array $constructorArgs = []): object|false {
        return __all_internal_dispatch('PDOStatement::fetchObject', $this, $class, $constructorArgs);
    }
    public function getAttribute(int $name): mixed {
        return __all_internal_dispatch('PDOStatement::getAttribute', $this, $name);
    }
    public function setAttribute(int $attribute, mixed $value): bool {
        return __all_internal_dispatch('PDOStatement::setAttribute', $this, $attribute, $value);
    }
    public function getColumnMeta(int $column): array|false {
        return __all_internal_dispatch('PDOStatement::getColumnMeta', $this, $column);
    }
    public function nextRowset(): bool {
        return false;
    }
    public function rowCount(): int {
        return __all_internal_dispatch('PDOStatement::rowCount', $this);
    }
    public function setFetchMode(int $mode, mixed ...$args): bool {
        return __all_internal_dispatch('PDOStatement::setFetchMode', $this, $mode, $args);
    }
    public function getIterator(): Iterator {
        return new PDOStatementIterator($this);
    }
    public function __clone(): void {
        throw new Error('Trying to clone an uncloneable object of class ' . static::class);
    }
    public function __sleep(): array {
        throw new Exception('Serialization of \'' . static::class . '\' is not allowed');
    }
    public function __wakeup(): void {
        throw new Exception('Unserialization of \'' . static::class . '\' is not allowed');
    }
}
class PDOStatementIterator implements Iterator {
    public function __construct(PDOStatement $stmt) {
        __all_internal_dispatch('PDOStatementIterator::__construct', $this, $stmt);
    }
    public function current(): mixed {
        return __all_internal_dispatch('PDOStatementIterator::current', $this);
    }
    public function key(): mixed {
        return __all_internal_dispatch('PDOStatementIterator::key', $this);
    }
    public function next(): void {
        __all_internal_dispatch('PDOStatementIterator::next', $this);
    }
    public function rewind(): void {
        __all_internal_dispatch('PDOStatementIterator::rewind', $this);
    }
    public function valid(): bool {
        return __all_internal_dispatch('PDOStatementIterator::valid', $this);
    }
}
'@
        if ($null -eq $script:ALLPhpPreludeTriggersV18) {
            $triggers = [System.Collections.Generic.HashSet[string]]::new(
                [AllPhp.ValidTextSymbols.Comparers]::Ascii)
            foreach ($word in @('try','catch','throw','Throwable','Stringable','Exception','Error','ErrorException',
                'RuntimeException','LogicException','BadFunctionCallException','BadMethodCallException','CompileError','ParseError',
                'DomainException','InvalidArgumentException','LengthException','OutOfRangeException',
                'OutOfBoundsException','OverflowException','RangeException','UnderflowException',
                'UnexpectedValueException','JsonException','TypeError','ArgumentCountError','ValueError',
                'ArithmeticError','DivisionByZeroError','AssertionError','UnhandledMatchError','Traversable','Iterator','EmptyIterator','OuterIterator','RecursiveIterator','IteratorAggregate','Countable','JsonSerializable','ArrayAccess','Serializable','__PHP_Incomplete_Class','Attribute','AllowDynamicProperties','Deprecated','NoDiscard','Override','DelayedTargetValidation','ReturnTypeWillChange','SensitiveParameter','SensitiveParameterValue','WeakReference','WeakMap','WeakMapIterator','MultipleIterator','Random\Engine','Random\CryptoSafeEngine','Random\RandomError','Random\BrokenRandomEngineError','Random\RandomException','Random\Engine\Mt19937','Random\Engine\PcgOneseq128XslRr64','Random\Engine\Xoshiro256StarStar','Random\Engine\Secure','Random\IntervalBoundary','Random\Randomizer','Filter\FilterException','Filter\FilterFailedException','FilterException','FilterFailedException','Generator','ClosedGeneratorException','Fiber','FiberError','ReflectionException','ReflectionType','ReflectionNamedType','ReflectionUnionType','ReflectionIntersectionType','ReflectionAttribute','ReflectionParameter','ReflectionProperty','ReflectionFunction','ReflectionMethod','ReflectionClass','ReflectionObject','ReflectionConstant','ReflectionClassConstant','UnitEnum','BackedEnum','PropertyHookType','RoundingMode','ReflectionEnum','ReflectionEnumUnitCase','ReflectionEnumBackedCase','SplObjectStorage','ArrayIterator','ArrayObject','IteratorIterator','InfiniteIterator','LimitIterator','SplFileInfo','RecursiveDirectoryIterator','FilterIterator','CallbackFilterIterator','RegexIterator','RecursiveArrayIterator','RecursiveIteratorIterator','SplDoublyLinkedList','SplStack','SplFixedArray','SplObserver','SplSubject','ReflectionReference','php_user_filter','Closure','DateTimeInterface','DateInterval','DateTimeZone','DateTime','DateTimeImmutable','Uri\UriComparisonMode','Uri\UriError','Uri\UriException','Uri\InvalidUriException','Uri\Rfc3986\Uri','Uri\WhatWg\UrlValidationErrorType','Uri\WhatWg\UrlValidationError','Uri\WhatWg\InvalidUrlException','Uri\WhatWg\Url','Directory','PhpToken','HashContext','BcMath\Number','BcMath','Number','XMLWriter','XmlWriter','XMLReader','XmlReader','XMLParser','XmlParser','DeflateContext','InflateContext','LibXMLError','libxml_get_errors','libxml_get_last_error','xml_parser_create','xml_parser_create_ns','deflate_init','inflate_init','xmlwriter_open_uri','xmlwriter_open_memory','GMP','gmp_init','gmp_import','gmp_export','gmp_intval','gmp_strval','gmp_add','gmp_sub','gmp_mul','gmp_div','gmp_div_q','gmp_div_r','gmp_div_qr','gmp_mod','gmp_divexact','gmp_pow','gmp_powm','gmp_sqrt','gmp_sqrtrem','gmp_root','gmp_rootrem','gmp_gcd','gmp_gcdext','gmp_lcm','gmp_invert','gmp_random_bits','gmp_random_range','ZipArchive','zip_open','SimpleXMLElement','SimpleXMLIterator','simplexml_load_string','simplexml_load_file','simplexml_import_dom','SQLite3','SQLite3Stmt','SQLite3Result','SQLite3Exception','PDO','PDOStatement','PDOException','PDORow','Pdo\Sqlite','PDO\Sqlite','Sqlite','pdo_drivers','dir','yield')) {
                [void]$triggers.Add($word)
            }
            $script:ALLPhpPreludeTriggersV18 = $triggers
        }
        $phpPreludeTriggers = $script:ALLPhpPreludeTriggersV18
        function Ensure-PhpSplObserverInterfaces {
            $newIfaceMethod = {
                param([string]$ownerName, [string]$mName, $mParams)
                return [pscustomobject]@{
                    Kind='functiondef'; Name=$mName; Owner=$ownerName; Visibility='public'; Static=$false
                    Abstract=$true; Final=$false; ReturnByRef=$false; ReturnType='void'
                    Params=$mParams; Body=$null; Expr=$null; StrictSourceUnit=$null; DefinitionLine=0
                    Attributes=@(); IsGenerator=$false
                }
            }
            $newParam = {
                param([string]$pName, [string]$tName)
                return [pscustomobject]@{
                    Name=$pName; Default=$null; Variadic=$false; DefinitionLine=0; CompilerPosition=0
                    ByRef=$false; TypeName=$tName; Promoted=$false; Visibility=''; SetVisibility=''
                    Readonly=$false; Final=$false; Attributes=@()
                }
            }
            if (-not $state.Interfaces.ContainsKey('SplObserver')) {
                $mDict = [System.Collections.Generic.Dictionary[string,object]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
                $mDict['update'] = & $newIfaceMethod 'SplObserver' 'update' @((& $newParam 'subject' 'SplSubject'))
                $state.Interfaces['SplObserver'] = [pscustomobject]@{
                    Name='SplObserver'; Parents=@(); Methods=$mDict; Properties=@()
                    Constants=[System.Collections.Generic.Dictionary[string,object]]::new([AllPhp.ValidTextSymbols.Comparers]::Constant)
                    Attributes=@(); IsInternalPrelude=$true
                }
            }
            if (-not $state.Interfaces.ContainsKey('SplSubject')) {
                $mDict = [System.Collections.Generic.Dictionary[string,object]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
                $mDict['attach'] = & $newIfaceMethod 'SplSubject' 'attach' @((& $newParam 'observer' 'SplObserver'))
                $mDict['detach'] = & $newIfaceMethod 'SplSubject' 'detach' @((& $newParam 'observer' 'SplObserver'))
                $mDict['notify'] = & $newIfaceMethod 'SplSubject' 'notify' @()
                $state.Interfaces['SplSubject'] = [pscustomobject]@{
                    Name='SplSubject'; Parents=@(); Methods=$mDict; Properties=@()
                    Constants=[System.Collections.Generic.Dictionary[string,object]]::new([AllPhp.ValidTextSymbols.Comparers]::Constant)
                    Attributes=@(); IsInternalPrelude=$true
                }
            }
        }
        function Ensure-PhpPrelude {
            if ($state.PreludeLoaded) { return }
            $state.PreludeLoaded = $true
            if ($null -ne $script:ALLPhpPreludeClassesCacheV17 -and $null -ne $script:ALLPhpPreludeInterfacesCacheV17) {
                foreach ($kv in $script:ALLPhpPreludeInterfacesCacheV17.GetEnumerator()) {
                    if (-not $state.Interfaces.ContainsKey($kv.Key)) {
                        $ifaceCached = $kv.Value
                        if (-not $ifaceCached.PSObject.Properties['IsInternalPrelude']) {
                            $ifaceCached | Add-Member -NotePropertyName IsInternalPrelude -NotePropertyValue $true -Force
                        }
                        $state.Interfaces[$kv.Key] = $ifaceCached
                    }
                }
                foreach ($kv in $script:ALLPhpPreludeClassesCacheV17.GetEnumerator()) {
                    if (-not $state.Classes.ContainsKey($kv.Key)) {
                        $cVal = $kv.Value
                        if ($cVal.PSObject.Properties['Enum'] -and [bool]$cVal.Enum) {
                            $state.Classes[$kv.Key] = $cVal
                        } else {
                            $state.Classes[$kv.Key] = [pscustomobject]@{
                                Name=$cVal.Name; Parent=$cVal.Parent; Methods=$cVal.Methods
                                Properties=$cVal.Properties; Constants=$cVal.Constants
                                StaticValues=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                                Interfaces=$cVal.Interfaces; Abstract=$cVal.Abstract; Final=$cVal.Final
                                Readonly=$cVal.Readonly; Traits=$cVal.Traits; Attributes=$cVal.Attributes
                                IsInternalPrelude=$true
                            }
                        }
                    }
                }
                Ensure-PhpSplObserverInterfaces
                return
            }
            $convertPreludePhpBytes = {
                param($rootNodes, [bool]$pack)
                $st = [System.Collections.Generic.Stack[object]]::new()
                $seenRefs = [System.Collections.Generic.HashSet[object]]::new([AllPhp.ObjectIdentity.RefEqComparer]::Instance)
                foreach ($rn in @($rootNodes)) {
                    if ($null -ne $rn) { $st.Push($rn) }
                }
                while ($st.Count -gt 0) {
                    $cur = $st.Pop()
                    if ($null -eq $cur -or $cur -is [string] -or $cur -is [ValueType]) { continue }
                    if ($cur -is [System.Collections.IList]) {
                        if (-not $seenRefs.Add($cur)) { continue }
                        for ($li = 0; $li -lt $cur.Count; $li++) {
                            $item = $cur[$li]
                            if ($null -eq $item -or $item -is [string] -or $item -is [ValueType]) { continue }
                            if ($pack -and $item -is [AllPhp.ByteValues.PhpBytes]) {
                                $cur[$li] = [pscustomobject]@{ __AllPhpBytesB64 = $item.ToBase64() }
                            } elseif (-not $pack -and $item -is [psobject] -and $item.PSObject.Properties['__AllPhpBytesB64']) {
                                $cur[$li] = [AllPhp.ByteValues.PhpBytes]::FromBase64([string]$item.__AllPhpBytesB64)
                            } else {
                                $st.Push($item)
                            }
                        }
                    } elseif ($cur -is [System.Collections.IDictionary]) {
                        if (-not $seenRefs.Add($cur)) { continue }
                        foreach ($dk in @($cur.Keys)) {
                            $dv = $cur[$dk]
                            if ($null -eq $dv -or $dv -is [string] -or $dv -is [ValueType]) { continue }
                            if ($pack -and $dv -is [AllPhp.ByteValues.PhpBytes]) {
                                $cur[$dk] = [pscustomobject]@{ __AllPhpBytesB64 = $dv.ToBase64() }
                            } elseif (-not $pack -and $dv -is [psobject] -and $dv.PSObject.Properties['__AllPhpBytesB64']) {
                                $cur[$dk] = [AllPhp.ByteValues.PhpBytes]::FromBase64([string]$dv.__AllPhpBytesB64)
                            } else {
                                $st.Push($dv)
                            }
                        }
                    } elseif ($cur -is [psobject]) {
                        if (-not $seenRefs.Add($cur)) { continue }
                        foreach ($p in $cur.PSObject.Properties) {
                            if ($null -eq $p -or -not $p.IsSettable) { continue }
                            $pv = $p.Value
                            if ($null -eq $pv -or $pv -is [string] -or $pv -is [ValueType]) { continue }
                            if ($pack -and $pv -is [AllPhp.ByteValues.PhpBytes]) {
                                $p.Value = [pscustomobject]@{ __AllPhpBytesB64 = $pv.ToBase64() }
                            } elseif (-not $pack -and $pv -is [psobject] -and $pv.PSObject.Properties['__AllPhpBytesB64']) {
                                $p.Value = [AllPhp.ByteValues.PhpBytes]::FromBase64([string]$pv.__AllPhpBytesB64)
                            } else {
                                $st.Push($pv)
                            }
                        }
                    }
                }
            }
            if ($null -eq $script:ALLPhpPreludeAstPrivateThrowableSourceLoaderV17) {
                $preCachePath = $null
                try {
                    $sha = [System.Security.Cryptography.SHA256]::Create()
                    try {
                        $hashBytes = $sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($phpPreludeSource))
                    } finally {
                        $sha.Dispose()
                    }
                    $hash16 = ([System.BitConverter]::ToString($hashBytes)).Replace('-', '').ToLowerInvariant().Substring(0, 16)
                    $preCachePath = [System.IO.Path]::Combine([System.IO.Path]::GetTempPath(), ('all_php_prelude_ast_v17_' + $hash16 + '.clixml'))
                    if ([System.IO.File]::Exists($preCachePath)) {
                        $loadedPayload = $null
                        for ($tryPre = 0; $tryPre -lt 5; $tryPre++) {
                            try {
                                $loadedPayload = Import-Clixml -LiteralPath $preCachePath
                                break
                            } catch {
                                if ($tryPre -lt 4) { Start-Sleep -Milliseconds 40 }
                            }
                        }
                        if ($null -ne $loadedPayload -and $loadedPayload -is [psobject] -and $loadedPayload.PSObject.Properties['Format'] -and $loadedPayload.Format -ceq 'allphp-ast-v2' -and $loadedPayload.PSObject.Properties['Nodes']) {
                            $restoredNodes = @($loadedPayload.Nodes)
                            & $convertPreludePhpBytes $restoredNodes $false
                            $script:ALLPhpPreludeAstPrivateThrowableSourceLoaderV17 = $restoredNodes
                        }
                    }
                } catch {
                    $script:ALLPhpPreludeAstPrivateThrowableSourceLoaderV17 = $null
                }
            }
            if ($null -eq $script:ALLPhpPreludeAstPrivateThrowableSourceLoaderV17) {
                $savedTokens = $state.Tokens
                $savedLines = $state.TokenLines
                $savedPos = $state.Pos
                $savedFallbacks = $state.NamespaceFallbacks
                $savedPreludeParsing = $state.ParsingInternalPrelude
                try {
                    $state.Tokens = [System.Collections.Generic.List[string]]::new()
                    $state.TokenLines = [System.Collections.Generic.List[int]]::new()
                    $state.Pos = 0
                    $state.NamespaceFallbacks = [System.Collections.Generic.Dictionary[int,string]]::new()
                    $state.ParsingInternalPrelude = $true
                    ConvertTo-PhpTokens $phpPreludeSource $state.Tokens $state.TokenLines
                    $nodes = [System.Collections.Generic.List[object]]::new()
                    while ((Peek-Token) -cne '(EOF)') { [void]$nodes.Add((Read-Statement)) }
                    $arrNodes = $nodes.ToArray()
                    if (-not [string]::IsNullOrEmpty($preCachePath) -and -not [System.IO.File]::Exists($preCachePath)) {
                        try {
                            & $convertPreludePhpBytes $arrNodes $true
                            $payload = [pscustomobject]@{ Format = 'allphp-ast-v2'; Nodes = $arrNodes }
                            $tmpCache = $preCachePath + '.tmp.' + $PID
                            Export-Clixml -LiteralPath $tmpCache -InputObject $payload -Depth 64 -Force
                            Move-Item -LiteralPath $tmpCache -Destination $preCachePath -Force
                        } catch {
                        } finally {
                            & $convertPreludePhpBytes $arrNodes $false
                        }
                    }
                    $script:ALLPhpPreludeAstPrivateThrowableSourceLoaderV17 = $arrNodes
                } finally {
                    $state.Tokens = $savedTokens
                    $state.TokenLines = $savedLines
                    $state.Pos = $savedPos
                    $state.NamespaceFallbacks = $savedFallbacks
                    $state.ParsingInternalPrelude = $savedPreludeParsing
                }
            }
            $savedLine = $state.Line
            $savedSteps = $state.Steps
            $savedObjSeq = $state.ObjectSeq
            $savedExecPrelude = $state.ParsingInternalPrelude
            $preClasses = [System.Collections.Generic.HashSet[string]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
            foreach ($k in $state.Classes.Keys) { [void]$preClasses.Add($k) }
            $preIfaces = [System.Collections.Generic.HashSet[string]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
            foreach ($k in $state.Interfaces.Keys) { [void]$preIfaces.Add($k) }
            $state.ParsingInternalPrelude = $true
            try {
                foreach ($node in $script:ALLPhpPreludeAstPrivateThrowableSourceLoaderV17) { Invoke-PhpStatement $node }
            } finally {
                $state.ParsingInternalPrelude = $savedExecPrelude
            }
            $state.Line = $savedLine
            $state.Steps = $savedSteps
            $state.ObjectSeq = $savedObjSeq
            $clsCache = [System.Collections.Generic.Dictionary[string,object]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
            foreach ($k in $state.Classes.Keys) {
                if (-not $preClasses.Contains($k)) {
                    $state.Classes[$k] | Add-Member -NotePropertyName IsInternalPrelude -NotePropertyValue $true -Force
                    $clsCache[$k] = $state.Classes[$k]
                }
            }
            $ifaceCache = [System.Collections.Generic.Dictionary[string,object]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
            foreach ($k in $state.Interfaces.Keys) {
                if (-not $preIfaces.Contains($k)) {
                    $state.Interfaces[$k] | Add-Member -NotePropertyName IsInternalPrelude -NotePropertyValue $true -Force
                    $ifaceCache[$k] = $state.Interfaces[$k]
                }
            }
            $script:ALLPhpPreludeClassesCacheV17 = $clsCache
            $script:ALLPhpPreludeInterfacesCacheV17 = $ifaceCache
            Ensure-PhpSplObserverInterfaces
        }
        # ---- Phase 8-4: PHP 8.4 Lazy Objects Runtime ----
        function Test-PhpPropertyIsVirtual($prop) {
            if ($null -eq $prop) { return $false }
            $hasG = ($prop.PSObject.Properties['GetHook'] -and $null -ne $prop.GetHook)
            $hasS = ($prop.PSObject.Properties['SetHook'] -and $null -ne $prop.SetHook)
            $backed = ($prop.PSObject.Properties['HookBacked'] -and [bool]$prop.HookBacked)
            return (($hasG -or $hasS) -and -not $backed)
        }
        function Get-PhpLazyEligibleSlots([string]$className) {
            $slots = [System.Collections.Generic.List[object]]::new()
            if ([string]::IsNullOrEmpty($className) -or $className -ieq 'stdClass' -or -not $state.Classes.ContainsKey($className)) {
                return ,($slots.ToArray())
            }
            $chain = Get-PhpClassChain $className
            $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
            for ($i = $chain.Count - 1; $i -ge 0; $i--) {
                foreach ($prop in $chain[$i].Properties) {
                    if ($prop.Static) { continue }
                    if (Test-PhpPropertyIsVirtual $prop) { continue }
                    $usePriv = ($prop.Visibility -eq 'private' -and ($i -gt 0 -or (Test-PhpPrivateShadowed $chain $i $prop.Name)))
                    $slotKey = if ($usePriv) { $prop.Owner + '::' + $prop.Name } else { [string]$prop.Name }
                    if (-not $seen.Add($slotKey)) { continue }
                    $decl = if ($usePriv) { $prop } else { Find-PhpProperty $className $prop.Name $false }
                    if ($null -eq $decl) { $decl = $prop }
                    if (Test-PhpPropertyIsVirtual $decl) { continue }
                    [void]$slots.Add([pscustomobject]@{
                        SlotKey = $slotKey
                        UsePrivateStore = $usePriv
                        Declared = $decl
                    })
                }
            }
            return ,($slots.ToArray())
        }
        function Get-PhpLazySlotKeyForDeclared([string]$objectClass, $declared) {
            if ($null -eq $declared) { return '' }
            if ($declared.Visibility -eq 'private' -and -not (Test-PhpNameEqual $declared.Owner $objectClass)) {
                return ($declared.Owner + '::' + $declared.Name)
            }
            if ($declared.Visibility -eq 'private' -and $state.Classes.ContainsKey($objectClass)) {
                $chain = Get-PhpClassChain $objectClass
                for ($ci = 0; $ci -lt $chain.Count; $ci++) {
                    if (Test-PhpNameEqual $chain[$ci].Name $declared.Owner) {
                        if ($ci -gt 0 -or (Test-PhpPrivateShadowed $chain $ci $declared.Name)) {
                            return ($declared.Owner + '::' + $declared.Name)
                        }
                        break
                    }
                }
            }
            return [string]$declared.Name
        }
        function Test-PhpIsUninitializedLazy($obj) {
            return ((Is-PhpObject $obj) -and
                $obj.PSObject.Properties['LazyState'] -and
                $null -ne $obj.LazyState -and
                -not [bool]$obj.LazyState.Initialized -and
                -not [bool]$obj.LazyState.Initializing)
        }
        function Resolve-PhpRealObject($obj) {
            $cur = $obj
            $guard = 0
            while ((Is-PhpObject $cur) -and
                $cur.PSObject.Properties['LazyState'] -and
                $null -ne $cur.LazyState -and
                $cur.LazyState.Mode -ceq 'proxy' -and
                [bool]$cur.LazyState.Initialized -and
                $null -ne $cur.LazyState.RealInstance -and
                $guard -lt 64) {
                $cur = $cur.LazyState.RealInstance
                $guard++
            }
            return $cur
        }
        function Assert-PhpClassCanBeLazy([string]$className) {
            if ($className -ieq 'stdClass') { return }
            if ($state.Interfaces.ContainsKey($className)) {
                Throw-PhpError 'Error' ('Cannot instantiate interface ' + (Format-PhpClassDisplayName $className))
            }
            if ($state.Traits.ContainsKey($className)) {
                Throw-PhpError 'Error' ('Cannot instantiate trait ' + (Format-PhpClassDisplayName $className))
            }
            if (-not $state.Classes.ContainsKey($className)) {
                Throw-PhpError 'ReflectionException' ('Class "' + $className + '" does not exist')
            }
            $cls = $state.Classes[$className]
            if ($cls.PSObject.Properties['Enum'] -and [bool]$cls.Enum) {
                Throw-PhpError 'Error' ('Cannot instantiate enum ' + (Format-PhpClassDisplayName $className))
            }
            if ([bool]$cls.Abstract) {
                Throw-PhpError 'Error' ('Cannot instantiate abstract class ' + (Format-PhpClassDisplayName $className))
            }
            if ($cls.PSObject.Properties['IsInternalPrelude'] -and [bool]$cls.IsInternalPrelude -and $className -ine 'stdClass') {
                Throw-PhpError 'Error' ('Cannot make instance of internal class lazy: ' + (Format-PhpClassDisplayName $className) + ' is internal')
            }
            foreach ($anc in (Get-PhpClassChain $className)) {
                if ($anc.Name -ine 'stdClass' -and $anc.PSObject.Properties['IsInternalPrelude'] -and [bool]$anc.IsInternalPrelude) {
                    Throw-PhpError 'Error' ('Cannot make instance of internal class lazy: ' + (Format-PhpClassDisplayName $className) + ' inherits internal class ' + (Format-PhpClassDisplayName $anc.Name))
                }
            }
        }
        function Get-PhpMagicGuardSet([string]$magicName) {
            switch ($magicName) {
                '__get' { return $state.MagicGetActive }
                '__set' { return $state.MagicSetActive }
                '__isset' { return $state.MagicIssetActive }
                '__unset' { return $state.MagicUnsetActive }
                default { return $null }
            }
        }
        function Test-PhpMagicGuardActive([string]$magicName, $obj, [string]$propName) {
            if (-not (Is-PhpObject $obj)) { return $false }
            $gSet = switch ($magicName) {
                '__get' { $state.MagicGetActive }
                '__set' { $state.MagicSetActive }
                '__isset' { $state.MagicIssetActive }
                '__unset' { $state.MagicUnsetActive }
                default { $null }
            }
            if ($null -eq $gSet -or $gSet.Count -eq 0) { return $false }
            $kSelf = ([string][System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($obj) + ':' + $propName)
            if ($gSet.Contains($kSelf)) { return $true }
            $real = Resolve-PhpRealObject $obj
            if (-not [object]::ReferenceEquals($real, $obj)) {
                $kReal = ([string][System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($real) + ':' + $propName)
                if ($gSet.Contains($kReal)) { return $true }
            }
            if ($real.PSObject.Properties['ProxyParents'] -and $null -ne $real.ProxyParents) {
                foreach ($wr in @($real.ProxyParents)) {
                    $pTarget = $wr.Target
                    if ($null -ne $pTarget) {
                        $kParent = ([string][System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($pTarget) + ':' + $propName)
                        if ($gSet.Contains($kParent)) { return $true }
                    }
                }
            }
            return $false
        }
        function Enter-PhpMagicGuard([string]$magicName, $obj, [string]$propName) {
            if (Test-PhpMagicGuardActive $magicName $obj $propName) { return $null }
            $real = Resolve-PhpRealObject $obj
            $key = ([string][System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($real) + ':' + $propName)
            $added = switch ($magicName) {
                '__get' { $state.MagicGetActive.Add($key) }
                '__set' { $state.MagicSetActive.Add($key) }
                '__isset' { $state.MagicIssetActive.Add($key) }
                '__unset' { $state.MagicUnsetActive.Add($key) }
                default { $false }
            }
            if ($added) { return $key }
            return $null
        }
        function Exit-PhpMagicGuard([string]$magicName, $guardKey) {
            if ([string]::IsNullOrEmpty([string]$guardKey)) { return }
            switch ($magicName) {
                '__get' { [void]$state.MagicGetActive.Remove([string]$guardKey) }
                '__set' { [void]$state.MagicSetActive.Remove([string]$guardKey) }
                '__isset' { [void]$state.MagicIssetActive.Remove([string]$guardKey) }
                '__unset' { [void]$state.MagicUnsetActive.Remove([string]$guardKey) }
            }
        }
        function Test-PhpLazyObjectHasIncomingRef($targetObj) {
            $stack = [System.Collections.Generic.Stack[object]]::new()
            $seen = [System.Collections.Generic.HashSet[int]]::new()
            $targetHid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($targetObj)
            [void]$seen.Add($targetHid)
            foreach ($v in $state.Vars.Values) { $stack.Push($v) }
            if (-not [object]::ReferenceEquals($state.Globals, $state.Vars)) {
                foreach ($v in $state.Globals.Values) { $stack.Push($v) }
            }
            foreach ($v in $state.FunctionStatics.Values) { $stack.Push($v) }
            foreach ($ownerFrame in $state.ReferenceOwnerFrames) {
                foreach ($v in $ownerFrame.Vars.Values) { $stack.Push($v) }
            }
            foreach ($clsDef in $state.Classes.Values) {
                if ($clsDef.PSObject.Properties['StaticValues'] -and $null -ne $clsDef.StaticValues) {
                    foreach ($v in $clsDef.StaticValues.Values) { $stack.Push($v) }
                }
            }
            foreach ($pv in $targetObj.Props.Values) { $stack.Push($pv) }
            if ($targetObj.PSObject.Properties['PrivateProps'] -and $null -ne $targetObj.PrivateProps) {
                foreach ($pv in $targetObj.PrivateProps.Values) { $stack.Push($pv) }
            }
            while ($stack.Count -gt 0) {
                $cur = $stack.Pop()
                if ($null -eq $cur) { continue }
                if (Is-PhpRefCell $cur) { $cur = $cur.Value; if ($null -eq $cur) { continue } }
                if ([object]::ReferenceEquals($cur, $targetObj)) { return $true }
                if (Is-PhpArray $cur) {
                    $hid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($cur.ReferenceBacking)
                    if ($seen.Add($hid)) {
                        foreach ($elem in $cur.Items.Values) { $stack.Push($elem) }
                    }
                } elseif (Is-PhpObject $cur) {
                    $hid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($cur)
                    if ($seen.Add($hid)) {
                        foreach ($pv in $cur.Props.Values) { $stack.Push($pv) }
                        if ($cur.PSObject.Properties['PrivateProps'] -and $null -ne $cur.PrivateProps) {
                            foreach ($pv in $cur.PrivateProps.Values) { $stack.Push($pv) }
                        }
                        if ($cur.PSObject.Properties['LazyState'] -and $null -ne $cur.LazyState -and $null -ne $cur.LazyState.RealInstance) {
                            $stack.Push($cur.LazyState.RealInstance)
                        }
                    }
                } elseif ($cur.PSObject.Properties['PhpType'] -and $cur.PhpType -ceq 'closure') {
                    $hid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($cur)
                    if ($seen.Add($hid)) {
                        if ($null -ne $cur.BoundThis) { $stack.Push($cur.BoundThis) }
                        if ($null -ne $cur.Captures) {
                            foreach ($cv in $cur.Captures.Values) { $stack.Push($cv) }
                        }
                    }
                }
            }
            return $false
        }
        function Test-PhpProxyRealClassCompatible([string]$proxyClass, [string]$realClass) {
            if (Test-PhpNameEqual $proxyClass $realClass) { return $true }
            if (-not (Test-PhpInstanceOf $proxyClass $realClass)) { return $false }
            $realSlots = Get-PhpLazyEligibleSlots $realClass
            $proxySlots = Get-PhpLazyEligibleSlots $proxyClass
            if ($proxySlots.Count -ne $realSlots.Count) { return $false }
            $realSlotSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
            foreach ($rs in $realSlots) {
                $rk = if ($rs.Declared.Visibility -ceq 'private') { [string]$rs.Declared.Owner + '::' + [string]$rs.Declared.Name } else { [string]$rs.Declared.Name }
                [void]$realSlotSet.Add($rk)
            }
            foreach ($ps in $proxySlots) {
                $pk = if ($ps.Declared.Visibility -ceq 'private') { [string]$ps.Declared.Owner + '::' + [string]$ps.Declared.Name } else { [string]$ps.Declared.Name }
                if (-not $realSlotSet.Contains($pk)) { return $false }
            }
            $chain = Get-PhpClassChain $proxyClass
            foreach ($cls in $chain) {
                if (Test-PhpNameEqual $cls.Name $realClass) { break }
                if ($cls.Methods.ContainsKey('__destruct') -and (Test-PhpNameEqual $cls.Methods['__destruct'].Owner $cls.Name)) { return $false }
                if ($cls.Methods.ContainsKey('__clone') -and (Test-PhpNameEqual $cls.Methods['__clone'].Owner $cls.Name)) { return $false }
            }
            return $true
        }
        function Realize-PhpLazyObjectIfComplete($obj) {
            if (-not (Test-PhpIsUninitializedLazy $obj)) { return }
            if ($null -eq $obj.LazyState.LazyProps -or $obj.LazyState.LazyProps.Count -eq 0) {
                $obj.LazyState = $null
            }
        }
        function Apply-PhpLazyDefaultToSlot($obj, $slotInfo) {
            $decl = $slotInfo.Declared
            $store = if ($slotInfo.UsePrivateStore -and $obj.PSObject.Properties['PrivateProps'] -and $null -ne $obj.PrivateProps) { $obj.PrivateProps } else { $obj.Props }
            $sKey = [string]$slotInfo.SlotKey
            if ($null -eq $decl.Default -and -not [string]::IsNullOrEmpty([string]$decl.TypeName)) {
                [void]$store.Remove($sKey)
                return
            }
            $prevCtx = $state.ClassContext
            $state.ClassContext = [string]$decl.Owner
            try {
                $val = if ($null -ne $decl.Default) { Invoke-PhpExpr $decl.Default } else { $null }
                if (-not [string]::IsNullOrEmpty([string]$decl.TypeName)) {
                    $val = Convert-PhpTypedValue $val ([string]$decl.TypeName) ('property ' + $decl.Name) $false (New-PhpPropertyTypedContext $decl)
                }
                $store[$sKey] = Copy-PhpValue $val
            } finally {
                $state.ClassContext = $prevCtx
            }
        }
        function Initialize-PhpLazyObject($obj) {
            if (-not (Is-PhpObject $obj)) { return $obj }
            $cur = $obj
            while ($cur.PSObject.Properties['LazyState'] -and $null -ne $cur.LazyState -and $cur.LazyState.Mode -ceq 'proxy' -and [bool]$cur.LazyState.Initialized -and $null -ne $cur.LazyState.RealInstance) {
                $cur = $cur.LazyState.RealInstance
            }
            if (-not ($cur.PSObject.Properties['LazyState'] -and $null -ne $cur.LazyState)) {
                return $cur
            }
            $ls = $cur.LazyState
            if ([bool]$ls.Initializing) { return $cur }
            if ([bool]$ls.Initialized) { return $cur }
            $hadRefBefore = Test-PhpLazyObjectHasIncomingRef $cur
            if ($ls.Mode -ceq 'ghost') {
                $backupProps = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                foreach ($k in $cur.Props.Keys) {
                    $pv = $cur.Props[$k]
                    $backupProps[$k] = if (Is-PhpRefCell $pv) { $pv } else { Copy-PhpValue $pv }
                }
                $backupPriv = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                if ($cur.PSObject.Properties['PrivateProps'] -and $null -ne $cur.PrivateProps) {
                    foreach ($k in $cur.PrivateProps.Keys) {
                        $pv = $cur.PrivateProps[$k]
                        $backupPriv[$k] = if (Is-PhpRefCell $pv) { $pv } else { Copy-PhpValue $pv }
                    }
                }
                $backupUnset = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                if ($cur.PSObject.Properties['UnsetProps'] -and $null -ne $cur.UnsetProps) {
                    foreach ($uk in $cur.UnsetProps) { [void]$backupUnset.Add($uk) }
                }
                $backupLazySet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                foreach ($lk in $ls.LazyProps) { [void]$backupLazySet.Add($lk) }
                $eligibleSlots = Get-PhpLazyEligibleSlots $cur.Class
                $ls.Initializing = $true
                $initSucceeded = $false
                $initErrThrown = $null
                $initRawErr = $null
                try {
                    foreach ($sl in $eligibleSlots) {
                        if ($backupLazySet.Contains([string]$sl.SlotKey)) {
                            Apply-PhpLazyDefaultToSlot $cur $sl
                        }
                    }
                    $ls.LazyProps.Clear()
                    try {
                        $ret = Invoke-PhpValueCallable $ls.Initializer @($cur) '' (New-PhpInternalCallPolicy $false)
                        if ($null -ne $ret) {
                            Throw-PhpError 'TypeError' 'Lazy object initializer must return NULL or no value'
                        }
                        $initSucceeded = $true
                        $cur.LazyState = $null
                    } catch {
                        if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                        $initRawErr = $_
                        $initErrThrown = Get-PhpThrown $_
                    }
                } finally {
                    if (-not $initSucceeded) {
                        $cur.Props.Clear()
                        foreach ($k in $backupProps.Keys) { $cur.Props[$k] = $backupProps[$k] }
                        if ($cur.PSObject.Properties['PrivateProps'] -and $null -ne $cur.PrivateProps) {
                            $cur.PrivateProps.Clear()
                            foreach ($k in $backupPriv.Keys) { $cur.PrivateProps[$k] = $backupPriv[$k] }
                        }
                        if ($cur.PSObject.Properties['UnsetProps'] -and $null -ne $cur.UnsetProps) {
                            $cur.UnsetProps.Clear()
                            foreach ($uk in $backupUnset) { [void]$cur.UnsetProps.Add($uk) }
                        }
                        $ls.LazyProps = $backupLazySet
                        $ls.Initializing = $false
                        $cur.LazyState = $ls
                    }
                }
                if ($null -ne $initRawErr) {
                    if ($hadRefBefore -and -not (Test-PhpLazyObjectHasIncomingRef $cur)) {
                        Ensure-PhpPrelude
                        $relErr = Invoke-PhpExpr ([pscustomobject]@{ Kind='new'; Name='Error'; Args=@([pscustomobject]@{ Kind='literal'; Value=(To-PhpBytes 'Lazy object was released during initialization') }) })
                        if ($null -ne $initErrThrown) {
                            Remove-PhpCaughtThrown $initRawErr
                            Set-PhpThrowablePrivateProp $relErr 'previous' $initErrThrown
                        }
                        Throw-PhpObject $relErr 'ALL PHP: Lazy object was released during initialization'
                    }
                    throw $initRawErr
                }
                if ($hadRefBefore -and -not (Test-PhpLazyObjectHasIncomingRef $cur)) {
                    Invoke-PhpSingleDestructor $cur $false
                    Throw-PhpError 'Error' 'Lazy object was released during initialization' 'ALL PHP: Lazy object was released during initialization'
                }
                return $cur
            } else {
                $ls.Initializing = $true
                $proxySucceeded = $false
                $proxyErrThrown = $null
                $proxyRawErr = $null
                $real = $null
                try {
                    try {
                        $real = Invoke-PhpValueCallable $ls.Initializer @($cur) '' (New-PhpInternalCallPolicy $false)
                        if (Is-PhpRefCell $real) { $real = $real.Value }
                        if (-not (Is-PhpObject $real)) {
                            Throw-PhpError 'TypeError' ('Lazy proxy factory must return an instance of a class compatible with ' + (Format-PhpClassDisplayName $cur.Class) + ', ' + (Get-PhpStrictUnionActualType $real) + ' returned')
                        }
                        if ([object]::ReferenceEquals($real, $cur) -or ($real.PSObject.Properties['LazyState'] -and $null -ne $real.LazyState)) {
                            Throw-PhpError 'Error' 'Lazy proxy factory must return a non-lazy object'
                        }
                        if (-not (Test-PhpProxyRealClassCompatible $cur.Class $real.Class)) {
                            Throw-PhpError 'TypeError' ('The real instance class ' + (Format-PhpClassDisplayName $real.Class) + ' is not compatible with the proxy class ' + (Format-PhpClassDisplayName $cur.Class) + '. The proxy must be a instance of the same class as the real instance, or a sub-class with no additional properties, and no overrides of the __destructor or __clone methods.')
                        }
                        $cur.Props.Clear()
                        if ($cur.PSObject.Properties['PrivateProps'] -and $null -ne $cur.PrivateProps) { $cur.PrivateProps.Clear() }
                        if ($cur.PSObject.Properties['UnsetProps'] -and $null -ne $cur.UnsetProps) { $cur.UnsetProps.Clear() }
                        $ls.Initialized = $true
                        $ls.Initializing = $false
                        $ls.Initializer = $null
                        $ls.LazyProps = $null
                        $ls.RealInstance = $real
                        if (-not $real.PSObject.Properties['ProxyParents']) {
                            $real | Add-Member -NotePropertyName ProxyParents -NotePropertyValue ([System.Collections.Generic.List[WeakReference]]::new()) -Force
                        }
                        [void]$real.ProxyParents.Add([WeakReference]::new($cur))
                        $proxySucceeded = $true
                    } catch {
                        if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                        $proxyRawErr = $_
                        $proxyErrThrown = Get-PhpThrown $_
                    }
                } finally {
                    if (-not $proxySucceeded) {
                        $ls.Initializing = $false
                    }
                }
                if ($null -ne $proxyRawErr) {
                    if ($hadRefBefore -and -not (Test-PhpLazyObjectHasIncomingRef $cur)) {
                        Ensure-PhpPrelude
                        $relErr = Invoke-PhpExpr ([pscustomobject]@{ Kind='new'; Name='Error'; Args=@([pscustomobject]@{ Kind='literal'; Value=(To-PhpBytes 'Lazy object was released during initialization') }) })
                        if ($null -ne $proxyErrThrown) {
                            Remove-PhpCaughtThrown $proxyRawErr
                            Set-PhpThrowablePrivateProp $relErr 'previous' $proxyErrThrown
                        }
                        Throw-PhpObject $relErr 'ALL PHP: Lazy object was released during initialization'
                    }
                    throw $proxyRawErr
                }
                if ($hadRefBefore -and -not (Test-PhpLazyObjectHasIncomingRef $cur)) {
                    Invoke-PhpSingleDestructor $real $false
                    Throw-PhpError 'Error' 'Lazy object was released during initialization' 'ALL PHP: Lazy object was released during initialization'
                }
                return $real
            }
        }
        function Validate-PhpLazyOptions([long]$options, [bool]$allowSkipDestructor, [string]$methodName, [int]$argNum) {
            $validMask = [long](8 -bor 16)
            if (($options -band (-bnot $validMask)) -ne 0) {
                Throw-PhpError 'ReflectionException' ('ReflectionClass::' + $methodName + '(): Argument #' + $argNum + ' ($options) contains invalid flags')
            }
            if (-not $allowSkipDestructor -and ($options -band 16) -ne 0) {
                Throw-PhpError 'ReflectionException' ('ReflectionClass::' + $methodName + '(): Argument #' + $argNum + ' ($options) does not accept ReflectionClass::SKIP_DESTRUCTOR')
            }
        }
        function Assert-PhpReflectorMatchesObject([string]$reflectorClass, $obj, [string]$methodName) {
            if (-not (Is-PhpObject $obj) -or -not (Test-PhpInstanceOf $obj.Class $reflectorClass)) {
                Throw-PhpError 'TypeError' ('ReflectionClass::' + $methodName + '(): Argument #1 ($object) must be of type ' + (Format-PhpClassDisplayName $reflectorClass) + ', ' + (Get-PhpStrictUnionActualType $obj) + ' given')
            }
        }
        function Remove-PhpTypedTargetBinding($store, [string]$key) {
            $hasSlot = if ($store -is [System.Collections.Specialized.OrderedDictionary]) { $store.Contains($key) } else { $store.ContainsKey($key) }
            if (-not $hasSlot) { return }
            $slotVal = $store[$key]
            if (-not (Is-PhpRefCell $slotVal)) { return }
            if ($slotVal.PSObject.Properties['TypedTargets'] -and $null -ne $slotVal.TypedTargets) {
                for ($ti = $slotVal.TypedTargets.Count - 1; $ti -ge 0; $ti--) {
                    $tt = $slotVal.TypedTargets[$ti]
                    if ([object]::ReferenceEquals($tt.Store, $store) -and $tt.Key -ceq $key) {
                        $slotVal.TypedTargets.RemoveAt($ti)
                    }
                }
            }
        }
        function Create-Or-Reset-PhpLazyObject([string]$targetClass, $existingObj, [string]$mode, $initializer, [long]$options, [string]$methodName, [int]$optArgNum) {
            $isReset = ($null -ne $existingObj)
            Validate-PhpLazyOptions $options $isReset $methodName $optArgNum
            [void](Assert-PhpValueCallable $initializer)
            Assert-PhpClassCanBeLazy $targetClass
            if ($isReset) {
                Assert-PhpReflectorMatchesObject $targetClass $existingObj $methodName
                if ($existingObj.PSObject.Properties['LazyState'] -and $null -ne $existingObj.LazyState) {
                    if ([bool]$existingObj.LazyState.Initializing) {
                        Throw-PhpError 'Error' 'Can not reset an object while it is being initialized'
                    }
                    if (-not [bool]$existingObj.LazyState.Initialized) {
                        Throw-PhpError 'ReflectionException' 'Object is already lazy'
                    }
                    if ($existingObj.LazyState.Mode -ceq 'proxy' -and $mode -ceq 'ghost') {
                        Throw-PhpError 'ReflectionException' 'Object is already lazy'
                    }
                }
                $objClass = [string]$existingObj.Class
                Assert-PhpClassCanBeLazy $objClass
                $wasInitProxy = ($existingObj.PSObject.Properties['LazyState'] -and $null -ne $existingObj.LazyState -and $existingObj.LazyState.Mode -ceq 'proxy' -and [bool]$existingObj.LazyState.Initialized)
                if (-not $wasInitProxy -and ($options -band 16) -eq 0) {
                    $dtor = Find-OptionalPhpMethod $objClass '__destruct'
                    if ($null -ne $dtor) {
                        $existingObj | Add-Member -NotePropertyName Destructed -NotePropertyValue $false -Force
                        Invoke-PhpSingleDestructor $existingObj $false
                    }
                }
                $existingObj | Add-Member -NotePropertyName Destructed -NotePropertyValue $false -Force
                $targetSlotKeys = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                foreach ($tsl in (Get-PhpLazyEligibleSlots $targetClass)) {
                    [void]$targetSlotKeys.Add([string]$tsl.SlotKey)
                }
                $objIsFinal = ($objClass -ne 'stdClass' -and $state.Classes.ContainsKey($objClass) -and [bool]$state.Classes[$objClass].Final)
                $allObjSlots = Get-PhpLazyEligibleSlots $objClass
                $resetLazySet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                foreach ($sl in $allObjSlots) {
                    $sKey = [string]$sl.SlotKey
                    $inTargetScope = $targetSlotKeys.Contains($sKey)
                    if (-not $inTargetScope -and -not $sl.UsePrivateStore) {
                        $targetDecl = Find-PhpProperty $targetClass ([string]$sl.Declared.Name) $false
                        if ($null -ne $targetDecl -and -not (Test-PhpPropertyIsVirtual $targetDecl)) {
                            $inTargetScope = $true
                        }
                    }
                    if (-not $inTargetScope) { continue }
                    $store = if ($sl.UsePrivateStore -and $existingObj.PSObject.Properties['PrivateProps'] -and $null -ne $existingObj.PrivateProps) { $existingObj.PrivateProps } else { $existingObj.Props }
                    $hasSlotVal = if ($store -is [System.Collections.Specialized.OrderedDictionary]) { $store.Contains($sKey) } else { $store.ContainsKey($sKey) }
                    $isSlotInitialized = ($hasSlotVal -and -not (Test-PhpTypedCellUninitialized $store[$sKey] $store $sKey))
                    if ($objIsFinal -and [bool]$sl.Declared.Readonly -and $isSlotInitialized) {
                        continue
                    }
                    Remove-PhpTypedTargetBinding $store $sKey
                    [void]$store.Remove($sKey)
                    if ($existingObj.PSObject.Properties['UnsetProps'] -and $null -ne $existingObj.UnsetProps) {
                        [void]$existingObj.UnsetProps.Remove($sKey)
                    }
                    [void]$resetLazySet.Add($sKey)
                }
                if ($targetClass -ieq $objClass) {
                    foreach ($dk in @($existingObj.Props.Keys)) {
                        $matchedDecl = $false
                        foreach ($sl in $allObjSlots) {
                            if (-not $sl.UsePrivateStore -and [string]$sl.SlotKey -ceq [string]$dk) { $matchedDecl = $true; break }
                        }
                        if (-not $matchedDecl) {
                            Remove-PhpTypedTargetBinding $existingObj.Props ([string]$dk)
                            [void]$existingObj.Props.Remove($dk)
                        }
                    }
                }
                if (-not ($existingObj.PSObject.Properties['PrivateProps'] -and $null -ne $existingObj.PrivateProps)) {
                    $existingObj | Add-Member -NotePropertyName PrivateProps -NotePropertyValue ([System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)) -Force
                }
                if (-not ($existingObj.PSObject.Properties['UnsetProps'] -and $null -ne $existingObj.UnsetProps)) {
                    $existingObj | Add-Member -NotePropertyName UnsetProps -NotePropertyValue ([System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)) -Force
                }
                if ($wasInitProxy) {
                    $existingObj | Add-Member -NotePropertyName LazyState -NotePropertyValue $null -Force
                    if ($state.TrackedObjects.Count -gt 0) {
                        [void](Reclaim-PhpUnreachableObjects $existingObj)
                    }
                }
                if ($resetLazySet.Count -eq 0) {
                    $existingObj | Add-Member -NotePropertyName LazyState -NotePropertyValue $null -Force
                } else {
                    $existingObj | Add-Member -NotePropertyName LazyState -NotePropertyValue ([pscustomobject]@{
                        Mode = $mode; Initialized = $false; Initializing = $false
                        Initializer = $initializer; Options = $options; LazyProps = $resetLazySet; RealInstance = $null
                    }) -Force
                }
                if (-not $wasInitProxy -and $state.TrackedObjects.Count -gt 0) {
                    [void](Reclaim-PhpUnreachableObjects $existingObj)
                }
                return $null
            }
            $obj = if ($targetClass -ieq 'stdClass') {
                New-PhpStdObject
            } else {
                $newObj = [pscustomobject]@{
                    PhpType = 'object'; Id = (New-PhpObjectId); Class = $targetClass
                    Props = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                    PrivateProps = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                    UnsetProps = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                }
                if (-not $state.ParsingInternalPrelude) { [void]$state.TrackedObjects.Add($newObj) }
                $newObj
            }
            $slots = Get-PhpLazyEligibleSlots $targetClass
            if ($slots.Count -gt 0) {
                $lazySet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                foreach ($sl in $slots) { [void]$lazySet.Add([string]$sl.SlotKey) }
                $obj | Add-Member -NotePropertyName LazyState -NotePropertyValue ([pscustomobject]@{
                    Mode = $mode; Initialized = $false; Initializing = $false
                    Initializer = $initializer; Options = $options; LazyProps = $lazySet; RealInstance = $null
                }) -Force
            }
            return $obj
        }
        function Get-PhpPropertyHookKey($obj, [string]$propName) {
            return ([string][System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($obj) + ':' + $propName)
        }
        function Test-PhpPropertyHookActive($obj, [string]$propName) {
            if ($state.PropertyHookActive.Contains((Get-PhpPropertyHookKey $obj $propName))) { return $true }
            $realObj = Resolve-PhpRealObject $obj
            if (-not [object]::ReferenceEquals($realObj, $obj) -and $state.PropertyHookActive.Contains((Get-PhpPropertyHookKey $realObj $propName))) { return $true }
            if ($obj.PSObject.Properties['ProxyParents'] -and $null -ne $obj.ProxyParents) {
                foreach ($wr in $obj.ProxyParents) {
                    $pObj = $wr.Target
                    if ($null -ne $pObj -and $state.PropertyHookActive.Contains((Get-PhpPropertyHookKey $pObj $propName))) { return $true }
                }
            }
            return $false
        }
        function Ensure-PhpPropertyTargetReady($object, $declared, [string]$propName, [string]$opKind) {
            if (-not (Is-PhpObject $object)) { return $object }
            $cur = Resolve-PhpRealObject $object
            if (-not (Test-PhpIsUninitializedLazy $cur)) { return $cur }
            $effectiveDecl = $declared
            if ($null -eq $effectiveDecl -and $cur.Class -ne 'stdClass' -and -not (Test-PhpNameEqual $cur.Class $object.Class)) {
                $effectiveDecl = Find-PhpPropertyForScope $cur.Class $propName $false
            }
            if ($null -ne $effectiveDecl) {
                $visOk = Test-PhpVisibilityAllowed $effectiveDecl.Visibility $effectiveDecl.Owner 'property' $propName
                if (-not $visOk) {
                    return $cur
                }
                if ($opKind -in @('read','isset') -and $effectiveDecl.PSObject.Properties['GetHook'] -and $null -ne $effectiveDecl.GetHook -and -not (Test-PhpPropertyHookActive $object $propName)) {
                    return $cur
                }
                if ($opKind -ceq 'write' -and $effectiveDecl.PSObject.Properties['SetHook'] -and $null -ne $effectiveDecl.SetHook -and -not (Test-PhpPropertyHookActive $object $propName)) {
                    return $cur
                }
                if (Test-PhpPropertyIsVirtual $effectiveDecl) {
                    return $cur
                }
                $slotKey = Get-PhpLazySlotKeyForDeclared $cur.Class $effectiveDecl
                if ($null -ne $cur.LazyState.LazyProps -and $cur.LazyState.LazyProps.Contains($slotKey)) {
                    [void](Initialize-PhpLazyObject $cur)
                    return (Resolve-PhpRealObject $object)
                }
                return $cur
            }
            if ($cur.Class -ne 'stdClass') {
                $staticShadow = Find-PhpProperty $cur.Class $propName $true
                if ($null -ne $staticShadow) { return $cur }
            }
            $magicName = switch ($opKind) {
                'read' { '__get' }
                'ref' { '__get' }
                'write' { '__set' }
                'isset' { '__isset' }
                'unset' { '__unset' }
                default { '' }
            }
            if ($magicName.Length -gt 0) {
                $magicDef = Find-OptionalPhpMethod $object.Class $magicName
                if ($null -ne $magicDef) {
                    if (-not (Test-PhpMagicGuardActive $magicName $object $propName)) {
                        return $cur
                    }
                }
            }
            [void](Initialize-PhpLazyObject $cur)
            return (Resolve-PhpRealObject $object)
        }
        # ---- Phase 2 & 3: Generators, Attributes/Reflection, and Polyglot Runtime Bridge ----
        function Test-PhpGeneratorHasFinally($definition) {
            if ($null -eq $definition) { return $false }
            if ($definition.PSObject.Properties['_HasFinally']) {
                return [bool]$definition._HasFinally
            }
            $hasFin = $false
            if ($null -eq $definition.Expr -and $null -ne $definition.Body) {
                $st = [System.Collections.Generic.Stack[object]]::new()
                $st.Push($definition.Body)
                while ($st.Count -gt 0) {
                    $cur = $st.Pop()
                    if ($null -eq $cur -or $cur -is [string] -or $cur -is [ValueType] -or $cur -is [AllPhp.ByteValues.PhpBytes]) { continue }
                    if ($cur -is [System.Collections.IList]) {
                        foreach ($item in $cur) { $st.Push($item) }
                        continue
                    }
                    if ($cur -isnot [pscustomobject]) { continue }
                    if ($cur.PSObject.Properties['Kind']) {
                        $ck = [string]$cur.Kind
                        if ($ck -ceq 'try' -and $null -ne $cur.Finally) {
                            $hasFin = $true
                            break
                        }
                        if ($ck -in @('closure','functiondef','classdef','interfacedef','traitdef')) {
                            continue
                        }
                    }
                    foreach ($pr in $cur.PSObject.Properties) {
                        if ($pr.Name -in @('StrictSourceUnit','Attributes','Params','ContainsLabels','_HasFinally')) { continue }
                        $st.Push($pr.Value)
                    }
                }
            }
            $definition | Add-Member -NotePropertyName _HasFinally -NotePropertyValue $hasFin -Force
            return $hasFin
        }
        function Test-PhpGeneratorHasGlobalOrStatic($definition) {
            if ($null -eq $definition) { return $false }
            if ($definition.PSObject.Properties['_HasGlobalOrStatic']) {
                return [bool]$definition._HasGlobalOrStatic
            }
            $hasGs = $false
            if ($null -eq $definition.Expr -and $null -ne $definition.Body) {
                $st = [System.Collections.Generic.Stack[object]]::new()
                $st.Push($definition.Body)
                while ($st.Count -gt 0) {
                    $cur = $st.Pop()
                    if ($null -eq $cur -or $cur -is [string] -or $cur -is [ValueType] -or $cur -is [AllPhp.ByteValues.PhpBytes]) { continue }
                    if ($cur -is [System.Collections.IList]) {
                        foreach ($item in $cur) { $st.Push($item) }
                        continue
                    }
                    if ($cur -isnot [pscustomobject]) { continue }
                    if ($cur.PSObject.Properties['Kind']) {
                        $ck = [string]$cur.Kind
                        if ($ck -ceq 'globaldecl' -or $ck -ceq 'staticdecl' -or $ck -ceq 'eval' -or $ck -ceq 'include') {
                            $hasGs = $true
                            break
                        }
                        if ($ck -in @('closure','functiondef','classdef','interfacedef','traitdef')) {
                            continue
                        }
                    }
                    foreach ($pr in $cur.PSObject.Properties) {
                        if ($pr.Name -in @('StrictSourceUnit','Attributes','Params','ContainsLabels','_HasFinally','_HasGlobalOrStatic','_TailYieldFromSet','_TailRecYfSpec')) { continue }
                        $st.Push($pr.Value)
                    }
                }
            }
            $definition | Add-Member -NotePropertyName _HasGlobalOrStatic -NotePropertyValue $hasGs -Force
            return $hasGs
        }
        function Test-PhpGeneratorNeedsDestruct($genObj) {
            if ($null -eq $genObj -or -not ($genObj.PSObject.Properties['GeneratorState']) -or $null -eq $genObj.GeneratorState) { return $false }
            $gs = $genObj.GeneratorState
            if (-not [bool]$gs.Started -or [bool]$gs.Finished) { return $false }
            $cur = $genObj
            $visited = [System.Collections.Generic.HashSet[int]]::new()
            $prevDef = $null
            while ($null -ne $cur -and $cur.PSObject.Properties['GeneratorState'] -and $null -ne $cur.GeneratorState) {
                $cgs = $cur.GeneratorState
                if (-not [bool]$cgs.Started -or [bool]$cgs.Finished) { break }
                if ((Test-PhpGeneratorHasFinally $cgs.Definition) -or $cgs.LiveYieldRefs.Count -gt 0) {
                    return $true
                }
                $chid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($cur)
                if (-not $visited.Add($chid)) { break }
                $del = $cgs.Delegate
                if ($null -ne $del -and $del.Kind -ceq 'generator' -and $null -ne $del.Gen) {
                    $nxt = $del.Gen
                    if ($null -ne $prevDef -and [object]::ReferenceEquals($cgs.Definition, $prevDef) -and [object]::ReferenceEquals($nxt.GeneratorState.Definition, $cgs.Definition)) {
                        return $false
                    }
                    $prevDef = $cgs.Definition
                    $cur = $nxt
                    continue
                }
                break
            }
            return $false
        }
        function Test-PhpNeedsPendingDtorDrop($val) {
            if ($null -eq $val) { return $false }
            if (Is-PhpArray $val) { return [bool]$state['HasDestructibleTracked'] }
            if (Is-PhpObject $val) {
                if ($val.Class -ieq 'Generator') {
                    return (Test-PhpGeneratorNeedsDestruct $val)
                }
                if ($null -ne (Find-OptionalPhpMethod $val.Class '__destruct')) { return $true }
                if ([bool]$state['HasDestructibleTracked'] -and $state.TrackedObjects.Count -le 64) { return $true }
                return $false
            }
            return $false
        }
        function Test-PhpYieldFromIsTail($definition, $yfNode) {
            if ($null -eq $definition -or $null -eq $yfNode) { return $false }
            if (-not $definition.PSObject.Properties['_TailYieldFromSet']) {
                $set = [System.Collections.Generic.HashSet[object]]::new([AllPhp.ObjectIdentity.RefEqComparer]::Instance)
                if ($null -eq $definition.Expr -and $null -ne $definition.Body) {
                    $st = [System.Collections.Generic.Stack[object]]::new()
                    $st.Push($definition.Body)
                    while ($st.Count -gt 0) {
                        $cur = $st.Pop()
                        if ($null -eq $cur -or $cur -isnot [pscustomobject] -or -not $cur.PSObject.Properties['Kind']) { continue }
                        $ck = [string]$cur.Kind
                        if ($ck -ceq 'block') {
                            $bl = $cur.Body
                            if ($null -ne $bl -and $bl.Count -gt 0) {
                                $st.Push($bl[$bl.Count - 1])
                            }
                        } elseif ($ck -ceq 'if') {
                            if ($null -ne $cur.Yes) { $st.Push($cur.Yes) }
                            if ($null -ne $cur.No) { $st.Push($cur.No) }
                        } elseif ($ck -ceq 'exprstmt') {
                            if ($null -ne $cur.Expr -and $cur.Expr.Kind -ceq 'yield_from') {
                                [void]$set.Add($cur.Expr)
                            }
                        }
                    }
                }
                $definition | Add-Member -NotePropertyName _TailYieldFromSet -NotePropertyValue $set -Force
            }
            return $definition._TailYieldFromSet.Contains($yfNode)
        }
        function Get-PhpTailRecYieldFromSpec($definition) {
            if ($null -eq $definition) { return $null }
            if ($definition.PSObject.Properties['_TailRecYfSpec']) {
                $cached = $definition._TailRecYfSpec
                if ($cached -is [bool] -and -not $cached) { return $null }
                return $cached
            }
            $spec = $false
            $defName = [string]$definition.Name
            if ($defName.Length -gt 0 -and $defName.IndexOf('\') -lt 0 -and
                $null -eq $definition.Expr -and $null -ne $definition.Body -and
                -not ($definition.PSObject.Properties['ReturnByRef'] -and [bool]$definition.ReturnByRef) -and
                -not (Test-PhpGeneratorHasFinally $definition) -and
                -not (Test-PhpGeneratorHasGlobalOrStatic $definition)) {
                $stmts = if ($definition.Body.Kind -ceq 'block') {
                    if ($null -ne $definition.Body.Body) { @($definition.Body.Body) } else { @() }
                } else {
                    @($definition.Body)
                }
                if ($stmts.Count -eq 1) {
                    $s0 = $stmts[0]
                    $paramsCount = if ($null -ne $definition.Params) { $definition.Params.Count } else { 0 }
                    if ($paramsCount -eq 0 -and $s0.Kind -ceq 'exprstmt' -and $null -ne $s0.Expr -and $s0.Expr.Kind -ceq 'yield_from') {
                        $yfExpr = $s0.Expr
                        $callN = $yfExpr.Expr
                        if ($null -ne $callN -and $callN.Kind -ceq 'call' -and
                            -not ($callN.PSObject.Properties['NameExpr'] -and $null -ne $callN.NameExpr) -and
                            ([string]$callN.Name).TrimStart([char]92) -ieq $defName -and
                            ($null -eq $callN.Args -or @($callN.Args).Count -eq 0)) {
                            $yfL = if ($yfExpr.PSObject.Properties['Line'] -and $null -ne $yfExpr.Line -and [long]$yfExpr.Line -gt 0) { [long]$yfExpr.Line } else { [long]0 }
                            $spec = [pscustomobject]@{ Mode='unconditional'; YieldFromLine=$yfL }
                        }
                    } elseif ($paramsCount -eq 1 -and $s0.Kind -ceq 'if' -and
                        (-not $s0.PSObject.Properties['ElseIfs'] -or $null -eq $s0.ElseIfs -or @($s0.ElseIfs).Count -eq 0)) {
                        $p0 = $definition.Params[0]
                        if (-not $p0.Variadic -and -not $p0.ByRef -and [string]::IsNullOrEmpty([string]$p0.TypeName)) {
                            $pName = [string]$p0.Name
                            $tNode = $s0.Test
                            $thenStmts = if ($null -ne $s0.Yes -and $s0.Yes.Kind -ceq 'block') {
                                if ($null -ne $s0.Yes.Body) { @($s0.Yes.Body) } else { @() }
                            } elseif ($null -ne $s0.Yes) {
                                @($s0.Yes)
                            } else { @() }
                            if ($null -ne $tNode -and $tNode.Kind -ceq 'binary' -and $tNode.Op -in @('<','<=','>','>=') -and
                                $tNode.Left.Kind -ceq 'variable' -and $tNode.Left.Name -ceq $pName -and
                                $tNode.Right.Kind -ceq 'literal' -and ($tNode.Right.Value -is [long]) -and
                                $thenStmts.Count -eq 1 -and $thenStmts[0].Kind -ceq 'exprstmt' -and
                                $null -ne $thenStmts[0].Expr -and $thenStmts[0].Expr.Kind -ceq 'yield_from') {
                                $yfExpr = $thenStmts[0].Expr
                                $callN = $yfExpr.Expr
                                if ($null -ne $callN -and $callN.Kind -ceq 'call' -and
                                    -not ($callN.PSObject.Properties['NameExpr'] -and $null -ne $callN.NameExpr) -and
                                    ([string]$callN.Name).TrimStart([char]92) -ieq $defName -and
                                    $null -ne $callN.Args -and @($callN.Args).Count -eq 1) {
                                    $arg0 = @($callN.Args)[0]
                                    $delta = [long]0
                                    if ($null -ne $arg0 -and $arg0.Kind -ceq 'update' -and [bool]$arg0.Prefix -and
                                        $arg0.Target.Kind -ceq 'variable' -and $arg0.Target.Name -ceq $pName) {
                                        if ($arg0.Op -ceq '++') { $delta = [long]1 }
                                        elseif ($arg0.Op -ceq '--') { $delta = [long]-1 }
                                    } elseif ($null -ne $arg0 -and $arg0.Kind -ceq 'binary' -and
                                        $arg0.Left.Kind -ceq 'variable' -and $arg0.Left.Name -ceq $pName -and
                                        $arg0.Right.Kind -ceq 'literal' -and ($arg0.Right.Value -is [long])) {
                                        $kv = [long]$arg0.Right.Value
                                        if ($arg0.Op -ceq '+') { $delta = $kv }
                                        elseif ($arg0.Op -ceq '-') { $delta = -$kv }
                                    }
                                    $dirOk = (($tNode.Op -in @('<','<=') -and $delta -gt 0) -or ($tNode.Op -in @('>','>=') -and $delta -lt 0))
                                    if ($dirOk) {
                                        $yfL = if ($yfExpr.PSObject.Properties['Line'] -and $null -ne $yfExpr.Line -and [long]$yfExpr.Line -gt 0) { [long]$yfExpr.Line } else { [long]0 }
                                        $spec = [pscustomobject]@{
                                            Mode = 'int_counter'; ParamName = $pName
                                            Op = [string]$tNode.Op; Limit = [long]$tNode.Right.Value
                                            Delta = $delta; YieldFromLine = $yfL
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            $definition | Add-Member -NotePropertyName _TailRecYfSpec -NotePropertyValue $spec -Force
            if ($spec -is [bool] -and -not $spec) { return $null }
            return $spec
        }
        function Test-PhpForBodyPureRepeatable($bodyNode, [string]$iterVarName, $preLoopVarNames) {
            if ($null -eq $bodyNode) { return $false }
            $checkedFns = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
            $stack = [System.Collections.Generic.Stack[object]]::new()
            $stack.Push([pscustomobject]@{ Node = $bodyNode; InFunc = $false })
            while ($stack.Count -gt 0) {
                $item = $stack.Pop()
                $cur = $item.Node
                $inF = [bool]$item.InFunc
                if ($null -eq $cur -or $cur -isnot [pscustomobject] -or -not $cur.PSObject.Properties['Kind']) { return $false }
                $ck = [string]$cur.Kind
                switch -Exact ($ck) {
                    'block' {
                        if ($null -ne $cur.Body) {
                            foreach ($bs in @($cur.Body)) {
                                if ($null -ne $bs) { $stack.Push([pscustomobject]@{ Node = $bs; InFunc = $inF }) }
                            }
                        }
                    }
                    'exprstmt' {
                        if ($null -eq $cur.Expr) { return $false }
                        $stack.Push([pscustomobject]@{ Node = $cur.Expr; InFunc = $inF })
                    }
                    'return' {
                        if (-not $inF) { return $false }
                        if ($null -ne $cur.Expr) { $stack.Push([pscustomobject]@{ Node = $cur.Expr; InFunc = $inF }) }
                    }
                    'if' {
                        if ($cur.PSObject.Properties['ElseIfs'] -and $null -ne $cur.ElseIfs -and @($cur.ElseIfs).Count -gt 0) { return $false }
                        if ($null -eq $cur.Test) { return $false }
                        $stack.Push([pscustomobject]@{ Node = $cur.Test; InFunc = $inF })
                        if ($null -ne $cur.Yes) { $stack.Push([pscustomobject]@{ Node = $cur.Yes; InFunc = $inF }) }
                        if ($null -ne $cur.No) { $stack.Push([pscustomobject]@{ Node = $cur.No; InFunc = $inF }) }
                    }
                    'assign' {
                        if ([string]$cur.Op -cne '=' -or $null -eq $cur.Target -or $null -eq $cur.Value) { return $false }
                        $tk = [string]$cur.Target.Kind
                        if (-not $inF -and $tk -cne 'variable') { return $false }
                        if ($inF -and $tk -cnotin @('variable','property','index')) { return $false }
                        $stack.Push([pscustomobject]@{ Node = $cur.Target; InFunc = $inF })
                        $stack.Push([pscustomobject]@{ Node = $cur.Value; InFunc = $inF })
                    }
                    'assign_expr' {
                        if ([string]$cur.Op -cne '=' -or $null -eq $cur.Target -or $null -eq $cur.Value) { return $false }
                        $tk = [string]$cur.Target.Kind
                        if (-not $inF -and $tk -cne 'variable') { return $false }
                        if ($inF -and $tk -cnotin @('variable','property','index')) { return $false }
                        $stack.Push([pscustomobject]@{ Node = $cur.Target; InFunc = $inF })
                        $stack.Push([pscustomobject]@{ Node = $cur.Value; InFunc = $inF })
                    }
                    'unset' {
                        $uTargets = if ($cur.PSObject.Properties['Targets'] -and $null -ne $cur.Targets) { @($cur.Targets) } elseif ($cur.PSObject.Properties['Target'] -and $null -ne $cur.Target) { @($cur.Target) } else { @() }
                        if ($uTargets.Count -eq 0) { return $false }
                        foreach ($ut in $uTargets) {
                            if ($null -eq $ut -or $ut.Kind -cne 'variable') { return $false }
                            $stack.Push([pscustomobject]@{ Node = $ut; InFunc = $inF })
                        }
                    }
                    'foreach' {
                        if ($null -eq $cur.Iter) { return $false }
                        if (-not $inF) {
                            if ($null -ne $cur.ValueName -and ($cur.ValueName -ceq $iterVarName -or $preLoopVarNames.Contains([string]$cur.ValueName))) { return $false }
                            if ($null -ne $cur.KeyName -and ($cur.KeyName -ceq $iterVarName -or $preLoopVarNames.Contains([string]$cur.KeyName))) { return $false }
                        }
                        $stack.Push([pscustomobject]@{ Node = $cur.Iter; InFunc = $inF })
                        if ($null -ne $cur.Body) { $stack.Push([pscustomobject]@{ Node = $cur.Body; InFunc = $inF }) }
                        if ($cur.PSObject.Properties['ValueTarget'] -and $null -ne $cur.ValueTarget) { $stack.Push([pscustomobject]@{ Node = $cur.ValueTarget; InFunc = $inF }) }
                        if ($cur.PSObject.Properties['KeyTarget'] -and $null -ne $cur.KeyTarget) { $stack.Push([pscustomobject]@{ Node = $cur.KeyTarget; InFunc = $inF }) }
                    }
                    'yield' {
                        if ($null -ne $cur.Key) { $stack.Push([pscustomobject]@{ Node = $cur.Key; InFunc = $inF }) }
                        if ($null -ne $cur.Value) { $stack.Push([pscustomobject]@{ Node = $cur.Value; InFunc = $inF }) }
                    }
                    'literal' { }
                    'variable' {
                        $vn = [string]$cur.Name
                        if ($vn -ceq 'this' -or $vn -cin @('GLOBALS','_SERVER','_GET','_POST','_COOKIE','_FILES','_ENV','_REQUEST')) { return $false }
                        if (-not $inF -and ($vn -ceq $iterVarName -or $preLoopVarNames.Contains($vn))) { return $false }
                    }
                    'array' {
                        if ($null -ne $cur.Entries) {
                            foreach ($entry in $cur.Entries) {
                                if ($null -eq $entry) { return $false }
                                if ($entry.PSObject.Properties['Skipped'] -and [bool]$entry.Skipped) { return $false }
                                if ($entry.PSObject.Properties['Spread'] -and [bool]$entry.Spread) { return $false }
                                if ($null -ne $entry.Key) { $stack.Push([pscustomobject]@{ Node = $entry.Key; InFunc = $inF }) }
                                if ($null -ne $entry.Value) { $stack.Push([pscustomobject]@{ Node = $entry.Value; InFunc = $inF }) }
                            }
                        }
                    }
                    'index' {
                        if ($null -eq $cur.Base) { return $false }
                        $stack.Push([pscustomobject]@{ Node = $cur.Base; InFunc = $inF })
                        if ($null -ne $cur.Key) { $stack.Push([pscustomobject]@{ Node = $cur.Key; InFunc = $inF }) }
                    }
                    'property' {
                        if ($cur.PSObject.Properties['NameExpr'] -and $null -ne $cur.NameExpr) { return $false }
                        if ($null -eq $cur.Base) { return $false }
                        $stack.Push([pscustomobject]@{ Node = $cur.Base; InFunc = $inF })
                    }
                    'new' {
                        if ($cur.PSObject.Properties['AnonymousClass'] -and $null -ne $cur.AnonymousClass) { return $false }
                        if ($cur.PSObject.Properties['ClassExpr'] -and $null -ne $cur.ClassExpr) { return $false }
                        if ($null -ne $cur.Args -and @($cur.Args).Count -gt 0) { return $false }
                        if (([string]$cur.Name).TrimStart([char]92) -ine 'stdClass') { return $false }
                    }
                    'call' {
                        if ($cur.PSObject.Properties['NameExpr'] -and $null -ne $cur.NameExpr) { return $false }
                        $cn = [string]$cur.Name
                        if ($cn -ceq 'unset') {
                            $uArgs = if ($null -ne $cur.Args) { @($cur.Args) } else { @() }
                            if ($uArgs.Count -eq 0) { return $false }
                            foreach ($ua in $uArgs) {
                                if ($null -eq $ua -or $ua.Kind -cne 'variable') { return $false }
                                $stack.Push([pscustomobject]@{ Node = $ua; InFunc = $inF })
                            }
                        } else {
                            if ($cn.IndexOf([char]92) -ge 0) { return $false }
                            if (-not $state.Functions.ContainsKey($cn)) { return $false }
                            $fnDef = $state.Functions[$cn]
                            if ($null -ne $fnDef.Expr -or $null -eq $fnDef.Body -or
                                ($fnDef.PSObject.Properties['ReturnByRef'] -and [bool]$fnDef.ReturnByRef) -or
                                ($fnDef.PSObject.Properties['Attributes'] -and $null -ne $fnDef.Attributes -and $fnDef.Attributes.Count -gt 0)) {
                                return $false
                            }
                            if ($null -ne $cur.Args) {
                                foreach ($ca in $cur.Args) {
                                    if ($null -eq $ca -or $ca.Kind -in @('named_argument','spread_argument')) { return $false }
                                    $stack.Push([pscustomobject]@{ Node = $ca; InFunc = $inF })
                                }
                            }
                            if ($inF -and $checkedFns.Contains($cn)) { return $false }
                            if ($checkedFns.Add($cn)) {
                                if ($checkedFns.Count -gt 8) { return $false }
                                $stack.Push([pscustomobject]@{ Node = $fnDef.Body; InFunc = $true })
                            }
                        }
                    }
                    'unary' {
                        if ($null -eq $cur.Arg) { return $false }
                        $stack.Push([pscustomobject]@{ Node = $cur.Arg; InFunc = $inF })
                    }
                    'binary' {
                        if ($null -eq $cur.Left -or $null -eq $cur.Right) { return $false }
                        $stack.Push([pscustomobject]@{ Node = $cur.Left; InFunc = $inF })
                        $stack.Push([pscustomobject]@{ Node = $cur.Right; InFunc = $inF })
                    }
                    'ternary' {
                        if ($null -eq $cur.Test -or $null -eq $cur.No) { return $false }
                        $stack.Push([pscustomobject]@{ Node = $cur.Test; InFunc = $inF })
                        if ($null -ne $cur.Yes) { $stack.Push([pscustomobject]@{ Node = $cur.Yes; InFunc = $inF }) }
                        $stack.Push([pscustomobject]@{ Node = $cur.No; InFunc = $inF })
                    }
                    default { return $false }
                }
            }
            return $true
        }
        function Invoke-PhpGeneratorLiveRefsSnapshot($genFrame) {
            if ($null -eq $genFrame -or $state.GeneratorReplayMute -ne 0) { return }
            $gs = $genFrame.State
            $gs.LiveYieldRefs.Clear()
            if ($null -ne $state.Vars) {
                foreach ($lv in $state.Vars.Values) {
                    if ($null -ne $lv -and $lv -is [pscustomobject]) { [void]$gs.LiveYieldRefs.Add($lv) }
                }
                if (Test-PhpGeneratorHasFinally $gs.Definition) {
                    if ($null -eq $gs.LiveYieldVars) {
                        $gs.LiveYieldVars = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                    } else {
                        $gs.LiveYieldVars.Clear()
                    }
                    foreach ($kv in $state.Vars.GetEnumerator()) {
                        $gs.LiveYieldVars[$kv.Key] = $kv.Value
                    }
                }
            }
            $rStart = [int]$genFrame.RefTmpStart
            for ($rti = $rStart; $rti -lt $state.ReferenceTemporaryRoots.Count; $rti++) {
                $rtv = $state.ReferenceTemporaryRoots[$rti]
                if ($null -ne $rtv -and $rtv -is [pscustomobject]) { [void]$gs.LiveYieldRefs.Add($rtv) }
            }
        }
        function Invoke-PhpYieldFromIteratorMethod($leaf, $chain, $iterObj, [string]$methodName, [long]$yfLine) {
            $leafInfo = Get-PhpGeneratorFrameDisplayInfo $leaf
            $hasYfParent = ($null -ne $chain -and $chain.Count -ge 2 -and [object]::ReferenceEquals($chain[$chain.Count - 1], $leaf))
            $calledFromGenMethod = ($state.CallStack.Count -gt 0 -and [string]$state.CallStack[$state.CallStack.Count - 1].Name -like 'Generator->*')
            if ($hasYfParent) {
                $immParentGen = $chain[$chain.Count - 2]
                $immParentInfo = Get-PhpGeneratorFrameDisplayInfo $immParentGen
                $leafLine = if ($null -ne $immParentGen.GeneratorState.Delegate) { [long]$immParentGen.GeneratorState.Delegate.YieldFromLine } else { $yfLine }
                $leafSrc = $immParentInfo.SourcePath
                [void]$state.CallStack.Add([pscustomobject]@{
                    Name=$leafInfo.Name; Line=$leafLine; SourcePath=$leafSrc; Args=$leafInfo.Args; Object=$leafInfo.Object
                    IsUserFrame=$true; IsInternalCallback=$false; PassedArgs=$leafInfo.Args; ParamNames=$leafInfo.ParamNames
                    YieldFromParentChain=$chain; YieldFromParentEndIdx=($chain.Count - 2)
                    YieldFromOuterLine=[long]$state.Line; YieldFromOuterSource=[string]$state.ScriptName
                    YieldFromOuterInternal=$calledFromGenMethod
                })
            } else {
                [void]$state.CallStack.Add([pscustomobject]@{
                    Name=$leafInfo.Name; Line=$yfLine; SourcePath=$leafInfo.SourcePath; Args=$leafInfo.Args; Object=$leafInfo.Object
                    IsUserFrame=$true; IsInternalCallback=$calledFromGenMethod; PassedArgs=$leafInfo.Args; ParamNames=$leafInfo.ParamNames
                })
            }
            $savedItLine = $state.Line
            $state.Line = $yfLine
            $prevLeafRunning = [bool]$leaf.GeneratorState.Running
            $leaf.GeneratorState.Running = $true
            try {
                return (Invoke-PhpMethod $iterObj $methodName @())
            } finally {
                $leaf.GeneratorState.Running = $prevLeafRunning
                $state.Line = $savedItLine
                if ($state.CallStack.Count -gt 0) { $state.CallStack.RemoveAt($state.CallStack.Count - 1) }
            }
        }
        function Get-PhpGeneratorFrameDisplayInfo($genObj) {
            $gs = $genObj.GeneratorState
            $def = $gs.Definition
            $isClosureFr = ($null -ne $gs.Closure -or [string]::IsNullOrEmpty([string]$def.Name) -or $def.Name -ceq '(closure)')
            $fName = if ($gs.Owner.Length -gt 0) {
                if ($null -ne $gs.Object) { $gs.Owner + '->' + $def.Name } else { $gs.Owner + '::' + $def.Name }
            } elseif ($isClosureFr) {
                Get-PhpClosureDisplayName $gs.Closure $def
            } else { [string]$def.Name }
            $defUnit = Get-PhpDefinitionUnit $def
            $fPath = if ($null -ne $defUnit -and $defUnit.PSObject.Properties['SourcePath'] -and -not [string]::IsNullOrEmpty([string]$defUnit.SourcePath)) { [string]$defUnit.SourcePath } else { [string]$state.ScriptName }
            $fArgs = if ($gs.PSObject.Properties['PassedArgs']) { @($gs.PassedArgs) } else { @() }
            $fParams = if ($gs.PSObject.Properties['ParamNames']) { @($gs.ParamNames) } else { @() }
            return [pscustomobject]@{
                Name = $fName; SourcePath = $fPath; Args = $fArgs; ParamNames = $fParams; IsClosure = $isClosureFr; Object = $gs.Object
            }
        }
        function New-PhpGeneratorObject($definition, $boundVars, $object, [string]$owner, $closure, $callPolicy, $passedArgs = @(), $paramNames = @()) {
            Ensure-PhpPrelude
            $allocMem = [long]0
            if ($state.MemoryLimitBytes -ge 0) {
                $allocMem = [long]8192
                Add-PhpMemoryAllocation $allocMem
            }
            $genState = [AllPhp.Runtime.GeneratorState]::new()
            if ($null -ne $boundVars -and $boundVars.Count -gt 0) {
                $initialVars = $genState.InitialVars
                foreach ($k in $boundVars.Keys) {
                    $v = $boundVars[$k]
                    if (Is-PhpRefCell $v) { $initialVars[$k] = $v }
                    else { $initialVars[$k] = Copy-PhpValue $v }
                }
            }
            $genState.Definition = $definition
            $genState.Owner = $owner
            $genState.Object = $object
            $genState.Closure = $closure
            $genState.CallPolicy = $callPolicy
            $genState.PassedArgs = @($passedArgs)
            $genState.ParamNames = @($paramNames)
            $genState.CalledClass = if ($state.ContainsKey('CalledClass')) { [string]$state['CalledClass'] } else { '' }
            $genState.PropertyHookKey = if ($definition.PSObject.Properties['PropertyHookKey']) { [string]$definition.PropertyHookKey } else { '' }
            $genState.MemBytes = $allocMem
            $props = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
            $genObj = [pscustomobject]@{
                PhpType = 'object'
                Id = (New-PhpObjectId)
                Class = 'Generator'
                Props = $props
                GeneratorState = $genState
            }
            if (-not $state.ParsingInternalPrelude) {
                [void]$state.TrackedObjects.Add($genObj)
                if (Test-PhpGeneratorHasFinally $definition) {
                    [void]$state.LiveObjects.Add($genObj)
                }
            }
            return $genObj
        }
        function Invoke-PhpSingleYield($keyVal, $valVal, [bool]$hasExplicitKey, $valRefCell = $null) {
            $gen = $state.ActiveGenerator
            if ($null -eq $gen) { throw 'ALL PHP: yield used outside generator' }
            $idx = $gen.YieldIndex
            $gen.YieldIndex++
            if ($hasExplicitKey) {
                if ($keyVal -is [long] -and $keyVal -ge $gen.NextAutoKey) {
                    $gen.NextAutoKey = $keyVal + 1
                }
                $effectiveKey = $keyVal
            } else {
                $effectiveKey = $gen.NextAutoKey
                $gen.NextAutoKey++
            }
            if ($idx -eq $gen.State.TargetStep) {
                if ([bool]$gen.State.ForceClosing) {
                    if ($state.GeneratorReplayMute -gt 0) { $state.GeneratorReplayMute-- }
                    if ($null -ne $gen.State.LiveYieldVars -and $gen.State.LiveYieldVars.Count -gt 0) {
                        foreach ($lvKv in $gen.State.LiveYieldVars.GetEnumerator()) {
                            $state.Vars[$lvKv.Key] = $lvKv.Value
                        }
                    }
                    $gen.ForceCloseThrown = $true
                    $fcSig = [System.Exception]::new('ALL PHP: generator force close')
                    $fcSig.Data['AllPhpGeneratorForceClose'] = $generatorForceCloseToken
                    throw $fcSig
                }
                $gen.State.HasYielded = $true
                $gen.State.CurrentKey = Copy-PhpValue $effectiveKey
                $gen.State.LastYieldedKey = $gen.State.CurrentKey
                if ($null -ne $valRefCell -and (Is-PhpRefCell $valRefCell)) {
                    $gen.State.CurrentRefCell = $valRefCell
                    $gen.State.CurrentValue = $valRefCell.Value
                    $gen.State.LastYieldedRefCell = $valRefCell
                    $gen.State.LastYieldedValue = $valRefCell.Value
                } else {
                    $gen.State.CurrentRefCell = $null
                    $gen.State.CurrentValue = Copy-PhpValue $valVal
                    $gen.State.LastYieldedRefCell = $null
                    $gen.State.LastYieldedValue = $gen.State.CurrentValue
                }
                Invoke-PhpGeneratorLiveRefsSnapshot $gen
                $sig = [System.Exception]::new('ALL PHP: generator yield suspension')
                $sig.Data['AllPhpGeneratorYield'] = $generatorYieldToken
                throw $sig
            }
            if (-not [bool]$gen.State.ForceClosing -and -not [bool]$gen.State.ResumeMuteUntilYieldFrom -and $idx + 1 -eq $gen.State.TargetStep) {
                if ($state.GeneratorReplayMute -gt 0) { $state.GeneratorReplayMute-- }
            }
            if ($gen.State.ThrownExceptions.ContainsKey($idx)) {
                $thrownObj = $gen.State.ThrownExceptions[$idx]
                Throw-PhpObject $thrownObj
            }
            if ($gen.State.SentValues.ContainsKey($idx)) {
                return (Copy-PhpValue $gen.State.SentValues[$idx])
            }
            return $null
        }
        function Step-PhpGenerator($genObject) {
            $gs = $genObject.GeneratorState
            if ($gs.Finished) { return }
            $gs.Started = $true
            $gs.Running = $true
            $oldGen = $state.ActiveGenerator
            $oldMute = $state.GeneratorReplayMute
            $oldVars = $state.Vars
            $oldFlow = $state.Flow
            $oldGlobals = $state.GlobalBindings
            $oldStatics = $state.StaticBindings
            $oldCallable = $state.CurrentCallable
            $oldStaticScope = $state['CurrentStaticScope']
            $oldContext = $state.ClassContext
            $oldCalledClass = $state['CalledClass']
            $oldTraitContext = $state.TraitContext
            $oldFnName = $state.CurrentFunctionName
            $oldMethodName = $state.CurrentMethodName
            $oldPropName = $state.CurrentPropertyName
            $oldReturnByRef = $state.ReturnByRef
            $definition = $gs.Definition
            $definitionUnit = Get-PhpDefinitionUnit $definition
            $oldFileContext = $null
            $activeFrame = [pscustomobject]@{
                GenObject = $genObject
                State = $gs
                YieldIndex = [long]0
                YieldFromIndex = [long]0
                NextAutoKey = [long]0
                FiberSuspendIndex = [long]0
                TryCaptureIndex = [long]0
                ForeachGenIndex = [long]0
                ForceCloseThrown = $false
                RefTmpStart = $state.ReferenceTemporaryRoots.Count
            }
            $state.ActiveGenerator = $activeFrame
            if ($gs.TargetStep -gt 0 -or $gs.YieldFromResults.Count -gt 0 -or [bool]$gs.ForceClosing) {
                $state.GeneratorReplayMute = $oldMute + 1
            }
            $varsCopy = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
            if ($gs.InitialVars.Count -gt 0) {
                foreach ($k in $gs.InitialVars.Keys) {
                    $v = $gs.InitialVars[$k]
                    if (Is-PhpRefCell $v) { $varsCopy[$k] = $v }
                    else { $varsCopy[$k] = Copy-PhpValue $v }
                }
            }
            $state.Vars = $varsCopy
            $state.Flow = @{ Returned=$false; ReturnedWithExpr=$false; Value=$null; RefCell=$null; LoopControl=$null; LoopDepth=0 }
            if (Test-PhpGeneratorHasGlobalOrStatic $definition) {
                $state.GlobalBindings = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                $state.StaticBindings = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
            } else {
                $state.GlobalBindings = $state.EmptyStringSet
                $state.StaticBindings = $state.EmptyStringSet
            }
            $state.ClassContext = if ($gs.Owner.Length -gt 0) { $gs.Owner } elseif ($null -ne $gs.Closure) { $gs.Closure.ClassContext } else { $null }
            $state['CalledClass'] = if ($gs.PSObject.Properties['CalledClass'] -and -not [string]::IsNullOrEmpty([string]$gs.CalledClass)) { [string]$gs.CalledClass } elseif ($null -ne $gs.Object) { [string]$gs.Object.Class } else { [string]$gs.Owner }
            if ($null -ne $gs.Closure) {
                $state.TraitContext = if ($gs.Closure.PSObject.Properties['TraitContext']) { [string]$gs.Closure.TraitContext } else { '' }
                $state.CurrentFunctionName = Get-PhpClosureDisplayName $gs.Closure $definition
                $state.CurrentMethodName = $state.CurrentFunctionName
                $state.CurrentPropertyName = ''
            } elseif ($gs.Owner.Length -gt 0) {
                $genTraitOwner = if ($definition.PSObject.Properties['TraitOwner'] -and -not [string]::IsNullOrEmpty([string]$definition.TraitOwner)) { [string]$definition.TraitOwner } else { '' }
                $genOrigMName = if ($definition.PSObject.Properties['OrigMethodName'] -and -not [string]::IsNullOrEmpty([string]$definition.OrigMethodName)) { [string]$definition.OrigMethodName } else { [string]$definition.Name }
                $state.TraitContext = $genTraitOwner
                $state.CurrentFunctionName = [string]$definition.Name
                $state.CurrentMethodName = if ($genTraitOwner.Length -gt 0) { $genTraitOwner + '::' + $genOrigMName } else { $gs.Owner + '::' + $definition.Name }
                $state.CurrentPropertyName = if ($definition.PSObject.Properties['PropertyHookName'] -and -not [string]::IsNullOrEmpty([string]$definition.PropertyHookName)) { [string]$definition.PropertyHookName } else { '' }
            } else {
                $state.TraitContext = ''
                $state.CurrentFunctionName = [string]$definition.Name
                $state.CurrentMethodName = [string]$definition.Name
                $state.CurrentPropertyName = if ($definition.PSObject.Properties['PropertyHookName'] -and -not [string]::IsNullOrEmpty([string]$definition.PropertyHookName)) { [string]$definition.PropertyHookName } else { '' }
            }
            $state.CurrentCallable = if ($null -ne $gs.Closure) { $state.CurrentFunctionName } elseif ($gs.Owner.Length -gt 0) { $gs.Owner + '::' + $definition.Name } else { $definition.Name }
            $state['CurrentStaticScope'] = if ($null -ne $gs.Closure) { '{closure#' + [string]$gs.Closure.Id + '}' } else { $state.CurrentCallable }
            $state.CallDepth++
            $isClosureGenFrame = ($null -ne $gs.Closure -or [string]::IsNullOrEmpty([string]$definition.Name) -or $definition.Name -ceq '(closure)')
            $calledFromGenMethod = (-not [bool]$gs.ForceClosing -and $state.CallStack.Count -gt 0 -and (([string]$state.CallStack[$state.CallStack.Count - 1].Name -like 'Generator->*') -or ([string]$state.CallStack[$state.CallStack.Count - 1].Name -in @('iterator_to_array','iterator_count'))))
            $isShutdownForceClose = ([bool]$gs.ForceClosing -and $gs.PSObject.Properties['ForceCloseInShutdown'] -and [bool]$gs.ForceCloseInShutdown)
            $genFrameName = if ($gs.Owner.Length -gt 0) {
                if ($null -ne $gs.Object) { $gs.Owner + '->' + $definition.Name } else { $gs.Owner + '::' + $definition.Name }
            } elseif ($isClosureGenFrame) {
                Get-PhpClosureDisplayName $gs.Closure $definition
            } else { [string]$definition.Name }
            $genPassed = if ($gs.PSObject.Properties['PassedArgs']) { @($gs.PassedArgs) } else { @() }
            $genParamNames = if ($gs.PSObject.Properties['ParamNames']) { @($gs.ParamNames) } else { @() }
            $yfChain = $state.ActiveYieldFromChain
            $hasYfParent = ($null -ne $yfChain -and $yfChain.Count -ge 2 -and [object]::ReferenceEquals($yfChain[$yfChain.Count - 1], $genObject))
            if ($hasYfParent) {
                $immParentGen = $yfChain[$yfChain.Count - 2]
                $immParentInfo = Get-PhpGeneratorFrameDisplayInfo $immParentGen
                $leafLine = if ($null -ne $immParentGen.GeneratorState.Delegate) { [long]$immParentGen.GeneratorState.Delegate.YieldFromLine } else { [long]$state.Line }
                $leafSrc = $immParentInfo.SourcePath
                [void]$state.CallStack.Add([pscustomobject]@{
                    Name=$genFrameName; Line=$leafLine; SourcePath=$leafSrc; Args=$genPassed; Object=$gs.Object
                    IsUserFrame=$true; IsInternalCallback=$false; PassedArgs=$genPassed; ParamNames=$genParamNames
                    YieldFromParentChain=$yfChain; YieldFromParentEndIdx=($yfChain.Count - 2)
                    YieldFromOuterLine=[long]$state.Line; YieldFromOuterSource=[string]$state.ScriptName
                    YieldFromOuterInternal=($calledFromGenMethod -or $isShutdownForceClose)
                })
            } else {
                [void]$state.CallStack.Add([pscustomobject]@{
                    Name=$genFrameName; Line=$state.Line; SourcePath=$state.ScriptName; Args=$genPassed; Object=$gs.Object
                    IsUserFrame=$true; IsInternalCallback=($isClosureGenFrame -or $calledFromGenMethod -or $isShutdownForceClose); PassedArgs=$genPassed; ParamNames=$genParamNames
                })
            }
            $genHookKey = if ($gs.PSObject.Properties['PropertyHookKey']) { [string]$gs.PropertyHookKey } else { '' }
            $addedGenHookKey = $false
            $genHasFinally = Test-PhpGeneratorHasFinally $definition
            try {
                if ($genHookKey.Length -gt 0) {
                    $addedGenHookKey = $state.PropertyHookActive.Add($genHookKey)
                }
                $oldFileContext = Enter-PhpSourceUnitContext $definitionUnit
                $state.ActiveSourceUnit = $definitionUnit
                if ($null -ne $gs.Object) { $state.Vars['this'] = $gs.Object }
                if ($null -ne $definition.Expr) {
                    $res = Invoke-PhpExpr $definition.Expr
                    $gs.ReturnValue = Copy-PhpValue $res
                    $gs.Returned = $true
                } else {
                    if ($gs.TargetStep -eq 0 -and $gs.YieldFromResults.Count -eq 0 -and -not [bool]$gs.ForceClosing -and $null -eq $gs.Closure -and $gs.Owner.Length -eq 0) {
                        $trSpec = Get-PhpTailRecYieldFromSpec $definition
                        if ($null -ne $trSpec -and $state.Functions.ContainsKey($definition.Name) -and [object]::ReferenceEquals($state.Functions[$definition.Name], $definition)) {
                            if ($trSpec.Mode -ceq 'unconditional') {
                                if ($state.MemoryLimitBytes -ge 0) {
                                    $avail = [long]$state.MemoryLimitBytes - [long]$state.MemoryBytes
                                    [long]$fitCount = if ($avail -ge 8192) { [long][Math]::Floor([decimal]$avail / [decimal]8192) } else { [long]0 }
                                    if ($fitCount -gt 0) {
                                        $state.MemoryBytes += ([long]$fitCount * [long]8192)
                                        if ($state.MemoryBytes -gt $state.PeakMemoryBytes) { $state.PeakMemoryBytes = $state.MemoryBytes }
                                    }
                                    if ($trSpec.YieldFromLine -gt 0) { $state.Line = [long]$trSpec.YieldFromLine }
                                    Add-PhpMemoryAllocation ([long]8192)
                                }
                            } elseif ($trSpec.Mode -ceq 'int_counter') {
                                $trPName = [string]$trSpec.ParamName
                                if ($state.Vars.ContainsKey($trPName) -and ($state.Vars[$trPName] -is [long])) {
                                    $curDec = [decimal][long]$state.Vars[$trPName]
                                    $limDec = [decimal][long]$trSpec.Limit
                                    $deltaDec = [decimal][long]$trSpec.Delta
                                    $trCondMet = $false
                                    $trDiff = [decimal]0
                                    switch -Exact ([string]$trSpec.Op) {
                                        '<'  { if ($curDec -lt $limDec) { $trCondMet = $true; $trDiff = $limDec - $curDec } }
                                        '<=' { if ($curDec -le $limDec) { $trCondMet = $true; $trDiff = $limDec - $curDec + [decimal]1 } }
                                        '>'  { if ($curDec -gt $limDec) { $trCondMet = $true; $trDiff = $curDec - $limDec } }
                                        '>=' { if ($curDec -ge $limDec) { $trCondMet = $true; $trDiff = $curDec - $limDec + [decimal]1 } }
                                    }
                                    if ($trCondMet) {
                                        $absD = [Math]::Abs($deltaDec)
                                        $remD = $trDiff % $absD
                                        $stepsDec = if ($remD -eq [decimal]0) { $trDiff / $absD } else { [Math]::Floor($trDiff / $absD) + [decimal]1 }
                                        $finalDec = $curDec + ($stepsDec * $deltaDec)
                                        if ($stepsDec -gt [decimal]200 -and $stepsDec -le [decimal]100000000 -and
                                            $finalDec -ge [decimal][long]::MinValue -and $finalDec -le [decimal][long]::MaxValue) {
                                            [long]$stepsCnt = [long]$stepsDec
                                            [long]$finalVal = [long]$finalDec
                                            if ($state.MaxSteps -eq [long]::MaxValue -or ($state.Steps + ($stepsCnt * 4)) -le $state.MaxSteps) {
                                                [long]$extraNeedBytes = [long]0
                                                if ($state.MemoryLimitBytes -ge 0) {
                                                    $totalNeedBytes = $stepsCnt * [long]8192
                                                    if (($state.MemoryBytes + $totalNeedBytes) -gt $state.MemoryLimitBytes) {
                                                        $avail = [long]$state.MemoryLimitBytes - [long]$state.MemoryBytes
                                                        [long]$fitCount = if ($avail -ge 8192) { [long][Math]::Floor([decimal]$avail / [decimal]8192) } else { [long]0 }
                                                        if ($fitCount -gt 0) {
                                                            $state.MemoryBytes += ([long]$fitCount * [long]8192)
                                                            if ($state.MemoryBytes -gt $state.PeakMemoryBytes) { $state.PeakMemoryBytes = $state.MemoryBytes }
                                                        }
                                                        if ($trSpec.YieldFromLine -gt 0) { $state.Line = [long]$trSpec.YieldFromLine }
                                                        Add-PhpMemoryAllocation ([long]8192)
                                                    }
                                                    $extraNeedBytes = ($stepsCnt - 1) * [long]8192
                                                    if ($extraNeedBytes -gt 0) { Add-PhpMemoryAllocation $extraNeedBytes }
                                                }
                                                $baseVars = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                                                $baseVars[$trPName] = $finalVal
                                                $baseGen = New-PhpGeneratorObject $definition $baseVars $null '' $null $gs.CallPolicy @($finalVal) @($trPName)
                                                if ($extraNeedBytes -gt 0) { $baseGen.GeneratorState.MemBytes += $extraNeedBytes }
                                                $gs.Delegate = [pscustomobject]@{
                                                    Kind = 'generator'; Gen = $baseGen; YieldFromIdx = [long]0
                                                    YieldFromLine = [long]$trSpec.YieldFromLine; OrigObject = $baseGen
                                                    FreshBind = $true; IsTail = $true
                                                }
                                                $gs.ActiveYieldFromIdx = [long]0
                                                [void]$baseGen.GeneratorState.Delegators.Add($genObject)
                                                return
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    Invoke-PhpStatement $definition.Body
                    if ($state.Flow.Returned) {
                        $gs.ReturnValue = Copy-PhpValue $state.Flow.Value
                        $gs.Returned = $true
                    } else {
                        $gs.ReturnValue = $null
                        $gs.Returned = $true
                    }
                }
                $gs.HadDestructibleOnFinish = ($state.GeneratorReplayMute -eq 0 -and $hasYfParent -and [bool]$state['HasDestructibleTracked'] -and ($varsCopy.Count -gt 0 -or $gs.LiveYieldRefs.Count -gt 0))
                $gs.Finished = $true
                if ($gs.MemBytes -gt 0) { Free-PhpMemoryAllocation $gs.MemBytes; $gs.MemBytes = [long]0 }
                $gs.CurrentKey = $null
                $gs.CurrentValue = $null
                $gs.CurrentRefCell = $null
                $gs.ResumeMuteUntilYieldFrom = $false
                $gs.LiveYieldRefs.Clear()
                if ($null -ne $gs.LiveYieldVars) { $gs.LiveYieldVars.Clear() }
                $gs.InitialVars.Clear()
                $varsCopy.Clear()
                if ($gs.PSObject.Properties['CapturedTryPendings']) { $gs.CapturedTryPendings.Clear() }
                if ($gs.PSObject.Properties['CapturedForeachGenerators']) { $gs.CapturedForeachGenerators.Clear() }
                if ($state.GeneratorReplayMute -eq 0 -and -not $hasYfParent -and $state.TrackedObjects.Count -gt 0 -and [bool]$state['HasDestructibleTracked']) {
                    Reclaim-PhpUnreachableObjects $gs.ReturnValue $null $false ($state.TrackedObjects.Count -gt 64)
                }
                if ($state.TrackedObjects.Count -le 128) { Update-PhpHasDestructibleTracked }
            } catch {
                if (Test-PhpGeneratorYield $_) {
                    $gs.ResumeMuteUntilYieldFrom = $false
                    if ($genHasFinally -or $gs.LiveYieldRefs.Count -gt 0) {
                        $state['HasDestructibleTracked'] = $true
                    }
                } elseif (Test-PhpGeneratorYieldFrom $_) {
                    $gs.ResumeMuteUntilYieldFrom = $false
                    if ($genHasFinally -or $gs.LiveYieldRefs.Count -gt 0 -or (Test-PhpGeneratorNeedsDestruct $genObject)) {
                        $state['HasDestructibleTracked'] = $true
                    }
                } elseif (Test-PhpGeneratorForceClose $_) {
                    $gs.Finished = $true
                    if ($gs.MemBytes -gt 0) { Free-PhpMemoryAllocation $gs.MemBytes; $gs.MemBytes = [long]0 }
                    $gs.CurrentKey = $null
                    $gs.CurrentValue = $null
                    $gs.CurrentRefCell = $null
                    $gs.ResumeMuteUntilYieldFrom = $false
                    $gs.LiveYieldRefs.Clear()
                    if ($null -ne $gs.LiveYieldVars) { $gs.LiveYieldVars.Clear() }
                    $gs.InitialVars.Clear()
                    if ($gs.PSObject.Properties['CapturedTryPendings']) { $gs.CapturedTryPendings.Clear() }
                    if ($gs.PSObject.Properties['CapturedForeachGenerators']) { $gs.CapturedForeachGenerators.Clear() }
                    if ($state.TrackedObjects.Count -le 128) { Update-PhpHasDestructibleTracked }
                } else {
                    $gs.Finished = $true
                    if ($gs.MemBytes -gt 0) { Free-PhpMemoryAllocation $gs.MemBytes; $gs.MemBytes = [long]0 }
                    $gs.Returned = $false
                    $gs.Aborted = $true
                    $gs.ReturnValue = $null
                    $gs.CurrentKey = $null
                    $gs.CurrentValue = $null
                    $gs.CurrentRefCell = $null
                    $gs.ResumeMuteUntilYieldFrom = $false
                    $gs.LiveYieldRefs.Clear()
                    if ($null -ne $gs.LiveYieldVars) { $gs.LiveYieldVars.Clear() }
                    $gs.InitialVars.Clear()
                    $varsCopy.Clear()
                    if ($gs.PSObject.Properties['CapturedTryPendings']) { $gs.CapturedTryPendings.Clear() }
                    if ($gs.PSObject.Properties['CapturedForeachGenerators']) { $gs.CapturedForeachGenerators.Clear() }
                    if ($state.TrackedObjects.Count -le 128) { Update-PhpHasDestructibleTracked }
                    throw
                }
            } finally {
                if ($addedGenHookKey) { [void]$state.PropertyHookActive.Remove($genHookKey) }
                if ($state.CallStack.Count -gt 0) { $state.CallStack.RemoveAt($state.CallStack.Count - 1) }
                $gs.Running = $false
                $state.CallDepth--
                if ($null -ne $oldFileContext) { Exit-PhpSourceUnitContext $oldFileContext }
                $state.Vars = $oldVars
                $state.Flow = $oldFlow
                $state.GlobalBindings = $oldGlobals
                $state.StaticBindings = $oldStatics
                $state.CurrentCallable = $oldCallable
                $state['CurrentStaticScope'] = $oldStaticScope
                $state.ClassContext = $oldContext
                $state['CalledClass'] = $oldCalledClass
                $state.TraitContext = $oldTraitContext
                $state.CurrentFunctionName = $oldFnName
                $state.CurrentMethodName = $oldMethodName
                $state.CurrentPropertyName = $oldPropName
                $state.ReturnByRef = $oldReturnByRef
                $state.ActiveGenerator = $oldGen
                $state.GeneratorReplayMute = $oldMute
            }
        }
        function Close-PhpGeneratorOnDestruct($genObj, [bool]$isShutdown = $false) {
            if ($null -eq $genObj -or -not ($genObj.PSObject.Properties['GeneratorState']) -or $null -eq $genObj.GeneratorState) { return }
            $gs = $genObj.GeneratorState
            if ([bool]$gs.Finished -or [bool]$gs.Running) { return }
            if (-not [bool]$gs.Started) {
                $gs.Finished = $true
                if ($gs.MemBytes -gt 0) { Free-PhpMemoryAllocation $gs.MemBytes; $gs.MemBytes = [long]0 }
                $gs.LiveYieldRefs.Clear()
                $gs.InitialVars.Clear()
                $gs.CapturedGlobals.Clear()
                if ($state.TrackedObjects.Count -le 128) { Update-PhpHasDestructibleTracked }
                return
            }
            $detachedInner = $null
            if ($null -ne $gs.Delegate) {
                $oldDel = $gs.Delegate
                $gs.Delegate = $null
                if ($oldDel.Kind -ceq 'generator' -and $null -ne $oldDel.Gen) {
                    $innerG = $oldDel.Gen
                    if ($null -ne $innerG.GeneratorState.Delegators) {
                        for ($di = $innerG.GeneratorState.Delegators.Count - 1; $di -ge 0; $di--) {
                            if ([object]::ReferenceEquals($innerG.GeneratorState.Delegators[$di], $genObj)) {
                                $innerG.GeneratorState.Delegators.RemoveAt($di)
                                break
                            }
                        }
                    }
                    if ([bool]$innerG.GeneratorState.Started -and -not [bool]$innerG.GeneratorState.Finished -and -not [bool]$innerG.GeneratorState.Running -and (Test-PhpGeneratorNeedsDestruct $innerG)) {
                        if (-not (Test-PhpObjectStillReferenced $innerG)) {
                            $detachedInner = $innerG
                        }
                    }
                }
            }
            if ($null -ne $detachedInner) {
                $detachedInner | Add-Member -NotePropertyName Destructed -NotePropertyValue $true -Force
                Close-PhpGeneratorOnDestruct $detachedInner $isShutdown
            }
            $hadLiveYieldRefs = ($gs.LiveYieldRefs.Count -gt 0)
            $gs.LiveYieldRefs.Clear()
            if ($hadLiveYieldRefs -and $state.GeneratorReplayMute -eq 0 -and -not $state.InReclaim -and $state.TrackedObjects.Count -gt 0 -and [bool]$state['HasDestructibleTracked']) {
                Reclaim-PhpUnreachableObjects $null $null $false ($state.TrackedObjects.Count -gt 64)
            }
            if (-not (Test-PhpGeneratorHasFinally $gs.Definition)) {
                $gs.Finished = $true
                if ($gs.MemBytes -gt 0) { Free-PhpMemoryAllocation $gs.MemBytes; $gs.MemBytes = [long]0 }
                $gs.ActiveYieldFromIdx = [long]-1
                $gs.CurrentValue = $null
                $gs.CurrentKey = $null
                $gs.CurrentRefCell = $null
                $gs.InitialVars.Clear()
                $gs.SentValues.Clear()
                $gs.ThrownExceptions.Clear()
                $gs.YieldFromResults.Clear()
                $gs.CapturedGlobals.Clear()
                if ($gs.PSObject.Properties['CapturedTryPendings']) { $gs.CapturedTryPendings.Clear() }
                if ($gs.PSObject.Properties['CapturedForeachGenerators']) { $gs.CapturedForeachGenerators.Clear() }
                if ($state.TrackedObjects.Count -le 128) { Update-PhpHasDestructibleTracked }
                return
            }
            $gs.ForceClosing = $true
            $inShut = ($isShutdown -or ($state.ContainsKey('InShutdownDestructors') -and [bool]$state['InShutdownDestructors']))
            $gs.ForceCloseInShutdown = $inShut
            try {
                Step-PhpGenerator $genObj
            } finally {
                $gs.ForceClosing = $false
                $gs.ForceCloseInShutdown = $false
                $gs.Finished = $true
                if ($gs.MemBytes -gt 0) { Free-PhpMemoryAllocation $gs.MemBytes; $gs.MemBytes = [long]0 }
                $gs.ActiveYieldFromIdx = [long]-1
                $gs.LiveYieldRefs.Clear()
                if ($null -ne $gs.LiveYieldVars) { $gs.LiveYieldVars.Clear() }
                $gs.InitialVars.Clear()
                $gs.CapturedGlobals.Clear()
                if ($gs.PSObject.Properties['CapturedTryPendings']) { $gs.CapturedTryPendings.Clear() }
                if ($gs.PSObject.Properties['CapturedForeachGenerators']) { $gs.CapturedForeachGenerators.Clear() }
                if ($state.TrackedObjects.Count -le 128) { Update-PhpHasDestructibleTracked }
            }
        }
        function Get-PhpGeneratorEffectiveState($genObj) {
            $cur = $genObj
            $guard = 0
            while ($null -ne $cur -and $cur.PSObject.Properties['GeneratorState'] -and $null -ne $cur.GeneratorState) {
                $gs = $cur.GeneratorState
                if ([bool]$gs.Finished) {
                    return [pscustomobject]@{ Valid=$false; Key=$null; Value=$null; RefCell=$null }
                }
                $del = $gs.Delegate
                if ($null -eq $del) {
                    return [pscustomobject]@{ Valid=$true; Key=$gs.CurrentKey; Value=$gs.CurrentValue; RefCell=$gs.CurrentRefCell }
                }
                if ($del.Kind -ceq 'array') {
                    if ($del.Index -ge $del.Keys.Count) {
                        return [pscustomobject]@{ Valid=$false; Key=$null; Value=$null; RefCell=$null }
                    }
                    return [pscustomobject]@{ Valid=$true; Key=$del.Keys[$del.Index]; Value=$del.Values[$del.Index]; RefCell=$null }
                }
                if ($del.Kind -ceq 'iterator') {
                    if (-not [bool]$del.HasCached) {
                        return [pscustomobject]@{ Valid=$false; Key=$null; Value=$null; RefCell=$null }
                    }
                    return [pscustomobject]@{ Valid=$true; Key=$del.CachedKey; Value=$del.CachedValue; RefCell=$null }
                }
                if ($del.Kind -ceq 'generator') {
                    $nxt = $del.Gen
                    if ($null -eq $nxt) { return [pscustomobject]@{ Valid=$false; Key=$null; Value=$null; RefCell=$null } }
                    if ([bool]$nxt.GeneratorState.Finished) {
                        if (-not [bool]$del.FreshBind -and [bool]$nxt.GeneratorState.Returned -and -not [bool]$nxt.GeneratorState.Aborted -and [bool]$nxt.GeneratorState.HasYielded) {
                            return [pscustomobject]@{ Valid=$true; Key=$nxt.GeneratorState.LastYieldedKey; Value=$nxt.GeneratorState.LastYieldedValue; RefCell=$nxt.GeneratorState.LastYieldedRefCell }
                        }
                        return [pscustomobject]@{ Valid=$false; Key=$null; Value=$null; RefCell=$null }
                    }
                    $cur = $nxt
                    $guard++
                    if ($guard -gt 1000000) { break }
                    continue
                }
                break
            }
            return [pscustomobject]@{ Valid=$false; Key=$null; Value=$null; RefCell=$null }
        }
        function Invoke-PhpGeneratorAction($rootGen, [string]$action, $payload = $null) {
            $rgs = $rootGen.GeneratorState
            if ([bool]$rgs.Running) {
                if ($action -ceq 'prime') { return }
                Throw-PhpError 'Error' 'Cannot resume an already running generator'
            }
            if ([bool]$rgs.Finished) {
                if ($action -ceq 'throw') { Throw-PhpObject $payload }
                return
            }
            if ($action -in @('next','send','throw')) {
                $rgs.HasAdvanced = $true
            }
            $chain = [System.Collections.Generic.List[object]]::new()
            [void]$chain.Add($rootGen)
            $walkCur = $rootGen
            while ($null -ne $walkCur.GeneratorState.Delegate -and $walkCur.GeneratorState.Delegate.Kind -ceq 'generator') {
                $nxt = $walkCur.GeneratorState.Delegate.Gen
                if ($null -eq $nxt -or [bool]$nxt.GeneratorState.Finished) { break }
                if ([bool]$nxt.GeneratorState.Running) {
                    if ($action -ceq 'prime') { break }
                    Throw-PhpError 'Error' 'Cannot resume an already running generator'
                }
                $walkCur.GeneratorState.Running = $true
                [void]$chain.Add($nxt)
                $walkCur = $nxt
            }
            $oldActiveChain = $state.ActiveYieldFromChain
            $state.ActiveYieldFromChain = $chain
            $actionPending = $action
            $pendingThrownFromLeaf = $null
            $driverRootMark = $state.ReferenceTemporaryRoots.Count
            [void]$state.ReferenceTemporaryRoots.Add($rootGen)
            try {
                while ($true) {
                    $leaf = $chain[$chain.Count - 1]
                    $lgs = $leaf.GeneratorState
                    if ([bool]$lgs.Finished) {
                        if ($chain.Count -eq 1) {
                            if ($actionPending -ceq 'throw') { Throw-PhpObject $payload }
                            break
                        }
                        $chain.RemoveAt($chain.Count - 1)
                        $parent = $chain[$chain.Count - 1]
                        $pgs = $parent.GeneratorState
                        $pgs.Running = $false
                        $del = $pgs.Delegate
                        $yfIdx = [long]$del.YieldFromIdx
                        $origChildDrop = if ($null -ne $del.OrigObject) { $del.OrigObject } else { $leaf }
                        $leafHadDtor = [bool]$lgs.HadDestructibleOnFinish
                        $lgs.HadDestructibleOnFinish = $false
                        $pendingChildDrop = if ($leafHadDtor -or (Test-PhpNeedsPendingDtorDrop $origChildDrop)) { $origChildDrop } else { $null }
                        if ($null -ne $lgs.Delegators) {
                            for ($di = $lgs.Delegators.Count - 1; $di -ge 0; $di--) {
                                if ([object]::ReferenceEquals($lgs.Delegators[$di], $parent)) {
                                    $lgs.Delegators.RemoveAt($di)
                                    break
                                }
                            }
                        }
                        $lgs.LiveYieldRefs.Clear()
                        $lgs.InitialVars.Clear()
                        $pgs.Delegate = $null
                        $pgs.ActiveYieldFromIdx = [long]-1
                        if ($null -ne $del -and $del.PSObject.Properties['IsTail'] -and [bool]$del.IsTail -and
                            [bool]$lgs.Returned -and -not [bool]$lgs.Aborted -and $null -eq $pendingThrownFromLeaf -and
                            $null -eq $pendingChildDrop -and -not (Test-PhpGeneratorHasFinally $pgs.Definition) -and
                            (-not [bool]$state['HasDestructibleTracked'] -or $pgs.LiveYieldRefs.Count -eq 0)) {
                            $pgs.Finished = $true
                            $pgs.Returned = $true
                            $pgs.ReturnValue = $null
                            $pgs.CurrentKey = $null
                            $pgs.CurrentValue = $null
                            $pgs.CurrentRefCell = $null
                            $pgs.ResumeMuteUntilYieldFrom = $false
                            $pgs.LiveYieldRefs.Clear()
                            $pgs.InitialVars.Clear()
                            $pgs.CapturedGlobals.Clear()
                            if ($pgs.MemBytes -gt 0) { Free-PhpMemoryAllocation $pgs.MemBytes; $pgs.MemBytes = [long]0 }
                            if ($state.TrackedObjects.Count -le 128) { Update-PhpHasDestructibleTracked }
                            continue
                        }
                        if ([bool]$lgs.Returned -and -not [bool]$lgs.Aborted) {
                            $pgs.YieldFromResults[$yfIdx] = [pscustomobject]@{ IsThrow=$false; Value=(Copy-PhpValue $lgs.ReturnValue); ErrorClass=''; ErrorMessage=''; PendingDtorDrop=$pendingChildDrop }
                        } elseif ($null -ne $pendingThrownFromLeaf) {
                            $pgs.YieldFromResults[$yfIdx] = [pscustomobject]@{ IsThrow=$true; Value=$pendingThrownFromLeaf; ErrorClass=''; ErrorMessage=''; PendingDtorDrop=$pendingChildDrop }
                            $pendingThrownFromLeaf = $null
                        } elseif ([bool]$del.FreshBind) {
                            $pgs.YieldFromResults[$yfIdx] = [pscustomobject]@{ IsThrow=$true; Value=$null; ErrorClass='Error'; ErrorMessage='Generator passed to yield from was aborted without proper return and is unable to continue'; PendingDtorDrop=$null }
                        } else {
                            $pgs.YieldFromResults[$yfIdx] = [pscustomobject]@{ IsThrow=$true; Value=$null; ErrorClass='ClosedGeneratorException'; ErrorMessage='Generator yielded from aborted, no return value available'; PendingDtorDrop=$null }
                        }
                        $pgs.LastResumedYieldFromIdx = $yfIdx
                        $pgs.ResumeMuteUntilYieldFrom = $true
                        try {
                            Step-PhpGenerator $parent
                        } catch {
                            if (($isCli -and (Test-PhpCliExit $_)) -or (Test-PhpFiberForceClose $_) -or (Test-PhpGeneratorForceClose $_)) { throw }
                            $thObj = Get-PhpThrown $_
                            if ($null -eq $thObj) { throw }
                            if ($chain.Count -gt 1) {
                                Remove-PhpCaughtThrown $_
                                $pendingThrownFromLeaf = $thObj
                            } else {
                                throw
                            }
                        }
                        continue
                    }
                    if ($null -ne $lgs.Delegate -and $lgs.Delegate.Kind -ceq 'generator') {
                        $del = $lgs.Delegate
                        $inner = $del.Gen
                        $igs = $inner.GeneratorState
                        if ([bool]$igs.Finished) {
                            if ($actionPending -ceq 'prime' -and -not [bool]$del.FreshBind -and [bool]$igs.Returned -and -not [bool]$igs.Aborted -and [bool]$igs.HasYielded) {
                                break
                            }
                            $yfIdx = [long]$del.YieldFromIdx
                            if ($null -ne $igs.Delegators) {
                                for ($di = $igs.Delegators.Count - 1; $di -ge 0; $di--) {
                                    if ([object]::ReferenceEquals($igs.Delegators[$di], $leaf)) {
                                        $igs.Delegators.RemoveAt($di)
                                        break
                                    }
                                }
                            }
                            $lgs.Delegate = $null
                            $lgs.ActiveYieldFromIdx = [long]-1
                            if ([bool]$igs.Returned -and -not [bool]$igs.Aborted) {
                                if (-not [bool]$del.FreshBind -and [bool]$igs.HasYielded) {
                                    if ($actionPending -ceq 'next' -or $actionPending -ceq 'send') {
                                        $actionPending = 'prime'
                                        $lgs.HasAdvanced = $true
                                    } elseif ($actionPending -ceq 'throw') {
                                        $actionPending = 'prime'
                                        $lgs.HasAdvanced = $true
                                        $lgs.YieldFromResults[$yfIdx] = [pscustomobject]@{ IsThrow=$true; Value=$payload; ErrorClass=''; ErrorMessage=''; PendingDtorDrop=$null }
                                        $lgs.LastResumedYieldFromIdx = $yfIdx
                                        $lgs.ResumeMuteUntilYieldFrom = $true
                                        try { Step-PhpGenerator $leaf } catch {
                                            if (($isCli -and (Test-PhpCliExit $_)) -or (Test-PhpFiberForceClose $_) -or (Test-PhpGeneratorForceClose $_)) { throw }
                                            $thObj = Get-PhpThrown $_
                                            if ($null -eq $thObj) { throw }
                                            if ($chain.Count -gt 1) { Remove-PhpCaughtThrown $_; $pendingThrownFromLeaf = $thObj } else { throw }
                                        }
                                        continue
                                    }
                                }
                                $lgs.YieldFromResults[$yfIdx] = [pscustomobject]@{ IsThrow=$false; Value=(Copy-PhpValue $igs.ReturnValue); ErrorClass=''; ErrorMessage=''; PendingDtorDrop=$null }
                            } else {
                                $actionPending = 'prime'
                                if ([bool]$del.FreshBind) {
                                    $lgs.YieldFromResults[$yfIdx] = [pscustomobject]@{ IsThrow=$true; Value=$null; ErrorClass='Error'; ErrorMessage='Generator passed to yield from was aborted without proper return and is unable to continue'; PendingDtorDrop=$null }
                                } else {
                                    $lgs.YieldFromResults[$yfIdx] = [pscustomobject]@{ IsThrow=$true; Value=$null; ErrorClass='ClosedGeneratorException'; ErrorMessage='Generator yielded from aborted, no return value available'; PendingDtorDrop=$null }
                                }
                            }
                            $lgs.LastResumedYieldFromIdx = $yfIdx
                            $lgs.ResumeMuteUntilYieldFrom = $true
                            try {
                                Step-PhpGenerator $leaf
                            } catch {
                                if (($isCli -and (Test-PhpCliExit $_)) -or (Test-PhpFiberForceClose $_) -or (Test-PhpGeneratorForceClose $_)) { throw }
                                $thObj = Get-PhpThrown $_
                                if ($null -eq $thObj) { throw }
                                if ($chain.Count -gt 1) { Remove-PhpCaughtThrown $_; $pendingThrownFromLeaf = $thObj } else { throw }
                            }
                            continue
                        }
                        if ([bool]$igs.Running) {
                            if ($actionPending -ceq 'prime') { break }
                            Throw-PhpError 'Error' 'Impossible to yield from the Generator being currently run'
                        }
                        if ([bool]$igs.Started) { $del.FreshBind = $false }
                        $lgs.Running = $true
                        [void]$chain.Add($inner)
                        continue
                    }
                    if (-not [bool]$lgs.Started) {
                        $lgs.TargetStep = [long]0
                        try {
                            Step-PhpGenerator $leaf
                        } catch {
                            if (($isCli -and (Test-PhpCliExit $_)) -or (Test-PhpFiberForceClose $_) -or (Test-PhpGeneratorForceClose $_)) { throw }
                            $thObj = Get-PhpThrown $_
                            if ($null -eq $thObj) { throw }
                            if ($chain.Count -gt 1) { Remove-PhpCaughtThrown $_; $pendingThrownFromLeaf = $thObj } else { throw }
                        }
                        if ([bool]$lgs.Finished -or $null -ne $lgs.Delegate) { continue }
                    }
                    if ($null -ne $lgs.Delegate -and $lgs.Delegate.Kind -ceq 'array') {
                        $del = $lgs.Delegate
                        if ($del.Index -ge $del.Keys.Count) {
                            $yfIdx = [long]$del.YieldFromIdx
                            $lgs.Delegate = $null
                            $lgs.ActiveYieldFromIdx = [long]-1
                            $lgs.YieldFromResults[$yfIdx] = [pscustomobject]@{ IsThrow=$false; Value=$null; ErrorClass=''; ErrorMessage=''; PendingDtorDrop=$null }
                            $lgs.LastResumedYieldFromIdx = $yfIdx
                            $lgs.ResumeMuteUntilYieldFrom = $true
                            try { Step-PhpGenerator $leaf } catch {
                                if (($isCli -and (Test-PhpCliExit $_)) -or (Test-PhpFiberForceClose $_) -or (Test-PhpGeneratorForceClose $_)) { throw }
                                $thObj = Get-PhpThrown $_
                                if ($null -eq $thObj) { throw }
                                if ($chain.Count -gt 1) { Remove-PhpCaughtThrown $_; $pendingThrownFromLeaf = $thObj } else { throw }
                            }
                            continue
                        }
                        $lgs.HasYielded = $true
                        $lgs.LastYieldedKey = $del.Keys[$del.Index]
                        $lgs.LastYieldedValue = $del.Values[$del.Index]
                        $lgs.LastYieldedRefCell = $null
                        if ($chain.Count -gt 1) { $chain[$chain.Count - 2].GeneratorState.Delegate.FreshBind = $false }
                        if ($actionPending -ceq 'prime' -or $actionPending -ceq 'get_return') { break }
                        if ($actionPending -ceq 'next' -or $actionPending -ceq 'send') {
                            $actionPending = 'prime'
                            $lgs.HasAdvanced = $true
                            $del.Index++
                            continue
                        }
                        if ($actionPending -ceq 'throw') {
                            $actionPending = 'prime'
                            $lgs.HasAdvanced = $true
                            $arrDrop = if (Test-PhpNeedsPendingDtorDrop $del.ArrayVal) { $del.ArrayVal } else { $null }
                            $yfIdx = [long]$del.YieldFromIdx
                            $lgs.Delegate = $null
                            $lgs.ActiveYieldFromIdx = [long]-1
                            $lgs.YieldFromResults[$yfIdx] = [pscustomobject]@{ IsThrow=$true; Value=$payload; ErrorClass=''; ErrorMessage=''; PendingDtorDrop=$arrDrop }
                            $lgs.LastResumedYieldFromIdx = $yfIdx
                            $lgs.ResumeMuteUntilYieldFrom = $true
                            try { Step-PhpGenerator $leaf } catch {
                                if (($isCli -and (Test-PhpCliExit $_)) -or (Test-PhpFiberForceClose $_) -or (Test-PhpGeneratorForceClose $_)) { throw }
                                $thObj = Get-PhpThrown $_
                                if ($null -eq $thObj) { throw }
                                if ($chain.Count -gt 1) { Remove-PhpCaughtThrown $_; $pendingThrownFromLeaf = $thObj } else { throw }
                            }
                            continue
                        }
                    }
                    if ($null -ne $lgs.Delegate -and $lgs.Delegate.Kind -ceq 'iterator') {
                        $del = $lgs.Delegate
                        $it = $del.Iter
                        $itRoot = $state.ReferenceTemporaryRoots.Count
                        [void]$state.ReferenceTemporaryRoots.Add($it)
                        try {
                            if (-not [bool]$del.Rewound) {
                                $del.Rewound = $true
                                try {
                                    [void](Invoke-PhpYieldFromIteratorMethod $leaf $chain $it 'rewind' ([long]$del.YieldFromLine))
                                    $itValid = Is-Truthy (Invoke-PhpYieldFromIteratorMethod $leaf $chain $it 'valid' ([long]$del.YieldFromLine))
                                    if ($itValid) {
                                        $del.CachedValue = Invoke-PhpYieldFromIteratorMethod $leaf $chain $it 'current' ([long]$del.YieldFromLine)
                                        $del.CachedKey = Invoke-PhpYieldFromIteratorMethod $leaf $chain $it 'key' ([long]$del.YieldFromLine)
                                        $del.HasCached = $true
                                    } else {
                                        $del.HasCached = $false
                                    }
                                } catch {
                                    if (($isCli -and (Test-PhpCliExit $_)) -or (Test-PhpFiberForceClose $_) -or (Test-PhpGeneratorForceClose $_)) { throw }
                                    $thObj = Get-PhpThrown $_
                                    if ($null -eq $thObj) { throw }
                                    Remove-PhpCaughtThrown $_
                                    $del.HasCached = $false
                                    $yfIdx = [long]$del.YieldFromIdx
                                    $lgs.Delegate = $null
                                    $lgs.ActiveYieldFromIdx = [long]-1
                                    $lgs.YieldFromResults[$yfIdx] = [pscustomobject]@{ IsThrow=$true; Value=$thObj; ErrorClass=''; ErrorMessage=''; PendingDtorDrop=$null }
                                    $lgs.LastResumedYieldFromIdx = $yfIdx
                                    $lgs.ResumeMuteUntilYieldFrom = $true
                                    try { Step-PhpGenerator $leaf } catch {
                                        if (($isCli -and (Test-PhpCliExit $_)) -or (Test-PhpFiberForceClose $_) -or (Test-PhpGeneratorForceClose $_)) { throw }
                                        $th2 = Get-PhpThrown $_
                                        if ($null -eq $th2) { throw }
                                        if ($chain.Count -gt 1) { Remove-PhpCaughtThrown $_; $pendingThrownFromLeaf = $th2 } else { throw }
                                    }
                                    continue
                                }
                                if (-not $itValid) {
                                    $yfIdx = [long]$del.YieldFromIdx
                                    $lgs.Delegate = $null
                                    $lgs.ActiveYieldFromIdx = [long]-1
                                    $lgs.YieldFromResults[$yfIdx] = [pscustomobject]@{ IsThrow=$false; Value=$null; ErrorClass=''; ErrorMessage=''; PendingDtorDrop=$null }
                                    $lgs.LastResumedYieldFromIdx = $yfIdx
                                    $lgs.ResumeMuteUntilYieldFrom = $true
                                    try { Step-PhpGenerator $leaf } catch {
                                        if (($isCli -and (Test-PhpCliExit $_)) -or (Test-PhpFiberForceClose $_) -or (Test-PhpGeneratorForceClose $_)) { throw }
                                        $th2 = Get-PhpThrown $_
                                        if ($null -eq $th2) { throw }
                                        if ($chain.Count -gt 1) { Remove-PhpCaughtThrown $_; $pendingThrownFromLeaf = $th2 } else { throw }
                                    }
                                    continue
                                }
                            }
                            $lgs.HasYielded = $true
                            if ($del.HasCached) {
                                $lgs.LastYieldedKey = $del.CachedKey
                                $lgs.LastYieldedValue = $del.CachedValue
                                $lgs.LastYieldedRefCell = $null
                            }
                            if ($chain.Count -gt 1) { $chain[$chain.Count - 2].GeneratorState.Delegate.FreshBind = $false }
                            if ($actionPending -ceq 'prime' -or $actionPending -ceq 'get_return') { break }
                            if ($actionPending -ceq 'next' -or $actionPending -ceq 'send') {
                                $actionPending = 'prime'
                                $lgs.HasAdvanced = $true
                                try {
                                    [void](Invoke-PhpYieldFromIteratorMethod $leaf $chain $it 'next' ([long]$del.YieldFromLine))
                                    $itValid = Is-Truthy (Invoke-PhpYieldFromIteratorMethod $leaf $chain $it 'valid' ([long]$del.YieldFromLine))
                                    if ($itValid) {
                                        $del.CachedValue = Invoke-PhpYieldFromIteratorMethod $leaf $chain $it 'current' ([long]$del.YieldFromLine)
                                        $del.CachedKey = Invoke-PhpYieldFromIteratorMethod $leaf $chain $it 'key' ([long]$del.YieldFromLine)
                                        $del.HasCached = $true
                                    } else {
                                        $del.HasCached = $false
                                    }
                                } catch {
                                    if (($isCli -and (Test-PhpCliExit $_)) -or (Test-PhpFiberForceClose $_) -or (Test-PhpGeneratorForceClose $_)) { throw }
                                    $thObj = Get-PhpThrown $_
                                    if ($null -eq $thObj) { throw }
                                    Remove-PhpCaughtThrown $_
                                    $del.HasCached = $false
                                    $yfIdx = [long]$del.YieldFromIdx
                                    $lgs.Delegate = $null
                                    $lgs.ActiveYieldFromIdx = [long]-1
                                    $lgs.YieldFromResults[$yfIdx] = [pscustomobject]@{ IsThrow=$true; Value=$thObj; ErrorClass=''; ErrorMessage=''; PendingDtorDrop=$null }
                                    $lgs.LastResumedYieldFromIdx = $yfIdx
                                    $lgs.ResumeMuteUntilYieldFrom = $true
                                    try { Step-PhpGenerator $leaf } catch {
                                        if (($isCli -and (Test-PhpCliExit $_)) -or (Test-PhpFiberForceClose $_) -or (Test-PhpGeneratorForceClose $_)) { throw }
                                        $th2 = Get-PhpThrown $_
                                        if ($null -eq $th2) { throw }
                                        if ($chain.Count -gt 1) { Remove-PhpCaughtThrown $_; $pendingThrownFromLeaf = $th2 } else { throw }
                                    }
                                    continue
                                }
                                if (-not $itValid) {
                                    $yfIdx = [long]$del.YieldFromIdx
                                    $lgs.Delegate = $null
                                    $lgs.ActiveYieldFromIdx = [long]-1
                                    $lgs.YieldFromResults[$yfIdx] = [pscustomobject]@{ IsThrow=$false; Value=$null; ErrorClass=''; ErrorMessage=''; PendingDtorDrop=$null }
                                    $lgs.LastResumedYieldFromIdx = $yfIdx
                                    $lgs.ResumeMuteUntilYieldFrom = $true
                                    try { Step-PhpGenerator $leaf } catch {
                                        if (($isCli -and (Test-PhpCliExit $_)) -or (Test-PhpFiberForceClose $_) -or (Test-PhpGeneratorForceClose $_)) { throw }
                                        $th2 = Get-PhpThrown $_
                                        if ($null -eq $th2) { throw }
                                        if ($chain.Count -gt 1) { Remove-PhpCaughtThrown $_; $pendingThrownFromLeaf = $th2 } else { throw }
                                    }
                                    continue
                                }
                                if ($del.HasCached) {
                                    $lgs.LastYieldedKey = $del.CachedKey
                                    $lgs.LastYieldedValue = $del.CachedValue
                                    $lgs.LastYieldedRefCell = $null
                                }
                                break
                            }
                            if ($actionPending -ceq 'throw') {
                                $actionPending = 'prime'
                                $lgs.HasAdvanced = $true
                                $origDrop = if (Test-PhpNeedsPendingDtorDrop $del.OrigObject) { $del.OrigObject } else { $null }
                                $del.HasCached = $false
                                $yfIdx = [long]$del.YieldFromIdx
                                $lgs.Delegate = $null
                                $lgs.ActiveYieldFromIdx = [long]-1
                                $lgs.YieldFromResults[$yfIdx] = [pscustomobject]@{ IsThrow=$true; Value=$payload; ErrorClass=''; ErrorMessage=''; PendingDtorDrop=$origDrop }
                                $lgs.LastResumedYieldFromIdx = $yfIdx
                                $lgs.ResumeMuteUntilYieldFrom = $true
                                try { Step-PhpGenerator $leaf } catch {
                                    if (($isCli -and (Test-PhpCliExit $_)) -or (Test-PhpFiberForceClose $_) -or (Test-PhpGeneratorForceClose $_)) { throw }
                                    $th2 = Get-PhpThrown $_
                                    if ($null -eq $th2) { throw }
                                    if ($chain.Count -gt 1) { Remove-PhpCaughtThrown $_; $pendingThrownFromLeaf = $th2 } else { throw }
                                }
                                continue
                            }
                        } finally {
                            Remove-PhpReferenceTemporaryRoots $itRoot
                        }
                    }
                    if ($chain.Count -gt 1) { $chain[$chain.Count - 2].GeneratorState.Delegate.FreshBind = $false }
                    if ($actionPending -ceq 'prime' -or $actionPending -ceq 'get_return') { break }
                    if ($actionPending -ceq 'next') {
                        $actionPending = 'prime'
                        $lgs.HasAdvanced = $true
                        $lgs.TargetStep++
                        try { Step-PhpGenerator $leaf } catch {
                            if (($isCli -and (Test-PhpCliExit $_)) -or (Test-PhpFiberForceClose $_) -or (Test-PhpGeneratorForceClose $_)) { throw }
                            $thObj = Get-PhpThrown $_
                            if ($null -eq $thObj) { throw }
                            if ($chain.Count -gt 1) { Remove-PhpCaughtThrown $_; $pendingThrownFromLeaf = $thObj } else { throw }
                        }
                        continue
                    }
                    if ($actionPending -ceq 'send') {
                        $actionPending = 'prime'
                        $lgs.HasAdvanced = $true
                        $lgs.SentValues[$lgs.TargetStep] = Copy-PhpValue $payload
                        $lgs.TargetStep++
                        try { Step-PhpGenerator $leaf } catch {
                            if (($isCli -and (Test-PhpCliExit $_)) -or (Test-PhpFiberForceClose $_) -or (Test-PhpGeneratorForceClose $_)) { throw }
                            $thObj = Get-PhpThrown $_
                            if ($null -eq $thObj) { throw }
                            if ($chain.Count -gt 1) { Remove-PhpCaughtThrown $_; $pendingThrownFromLeaf = $thObj } else { throw }
                        }
                        continue
                    }
                    if ($actionPending -ceq 'throw') {
                        $actionPending = 'prime'
                        $lgs.HasAdvanced = $true
                        $lgs.ThrownExceptions[$lgs.TargetStep] = $payload
                        $lgs.TargetStep++
                        try { Step-PhpGenerator $leaf } catch {
                            if (($isCli -and (Test-PhpCliExit $_)) -or (Test-PhpFiberForceClose $_) -or (Test-PhpGeneratorForceClose $_)) { throw }
                            $thObj = Get-PhpThrown $_
                            if ($null -eq $thObj) { throw }
                            if ($chain.Count -gt 1) { Remove-PhpCaughtThrown $_; $pendingThrownFromLeaf = $thObj } else { throw }
                        }
                        continue
                    }
                    break
                }
            } catch {
                if (Test-PhpFiberForceClose $_) {
                    $fcErr = $_
                    $inShutFc = ($state.ContainsKey('InShutdownDestructors') -and [bool]$state['InShutdownDestructors'])
                    for ($ci = $chain.Count - 1; $ci -ge 0; $ci--) {
                        $cg = $chain[$ci]
                        $chain.RemoveAt($ci)
                        $cgs = $cg.GeneratorState
                        $cgs.Running = $false
                        if (-not [bool]$cgs.Finished) {
                            $cg | Add-Member -NotePropertyName Destructed -NotePropertyValue $true -Force
                            Close-PhpGeneratorOnDestruct $cg $inShutFc
                        }
                    }
                    throw $fcErr
                }
                throw
            } finally {
                for ($ci = 0; $ci -lt $chain.Count; $ci++) {
                    $chain[$ci].GeneratorState.Running = $false
                }
                $state.ActiveYieldFromChain = $oldActiveChain
                Remove-PhpReferenceTemporaryRoots $driverRootMark
            }
        }
        function Ensure-PhpGeneratorStarted($genObject) {
            Invoke-PhpGeneratorAction $genObject 'prime'
        }
        function Resolve-PhpFramePassedArgs($frame) {
            if ($null -eq $frame) { return @() }
            if ($null -ne $frame.PassedArgs) { return $frame.PassedArgs }
            $resolvedPassed = [System.Collections.Generic.List[object]]::new()
            $nvParams = if ($frame.PSObject.Properties['ParamNames'] -and $null -ne $frame.ParamNames) { @($frame.ParamNames) } else { @() }
            $posSlot = 0
            foreach ($fArg in @($frame.Args)) {
                if ($null -ne $fArg -and $fArg.PSObject.Properties['PhpType'] -and $fArg.PhpType -ceq 'named_argument') {
                    continue
                }
                if ($posSlot -lt $nvParams.Count -and $state.Vars.ContainsKey($nvParams[$posSlot])) {
                    [void]$resolvedPassed.Add((Copy-PhpValue (Get-PhpVariableValue $nvParams[$posSlot])))
                } else {
                    $rawItem = $fArg
                    if ($null -ne $rawItem -and $rawItem.PSObject.Properties['PhpType'] -and $rawItem.PhpType -ceq 'refargument') {
                        $rawItem = $rawItem.Cell.Value
                    }
                    if (Is-PhpRefCell $rawItem) { $rawItem = $rawItem.Value }
                    [void]$resolvedPassed.Add((Copy-PhpValue $rawItem))
                }
                $posSlot++
            }
            $frame.PassedArgs = $resolvedPassed.ToArray()
            return $frame.PassedArgs
        }
        function Get-PhpCurrentUserCallFrame([string]$fnName) {
            for ($i = $state.CallStack.Count - 1; $i -ge 0; $i--) {
                $frame = $state.CallStack[$i]
                if ($frame.PSObject.Properties['IsUserFrame'] -and $frame.IsUserFrame) {
                    if ($null -eq $frame.PassedArgs) { [void](Resolve-PhpFramePassedArgs $frame) }
                    return $frame
                }
                if ($frame.Name -in @('include','require','include_once','require_once')) {
                    break
                }
            }
            $msg = if ($fnName -ceq 'func_num_args') { 'func_num_args() must be called from a function context' } else { $fnName + '() cannot be called from the global scope' }
            Throw-PhpError 'Error' $msg ('ALL PHP: ' + $fnName + '() must be called from a function context')
        }
        function New-PhpReflectionNamedType([string]$rawType) {
            if ([string]::IsNullOrEmpty($rawType)) { return $null }
            Ensure-PhpPrelude
            $allowsNull = $false
            $clean = $rawType.Trim()
            if ($clean.StartsWith('?')) {
                $allowsNull = $true
                $clean = $clean.Substring(1)
            }
            $parts = @($clean -split '\|')
            if ($parts -contains 'null' -or $clean -ieq 'mixed') { $allowsNull = $true }
            $nonNullParts = @($parts | Where-Object { $_ -ine 'null' })
            if ($parts.Count -gt 1) {
                if ($nonNullParts.Count -eq 1 -and -not $nonNullParts[0].Contains('&')) {
                    $singleName = $nonNullParts[0].TrimStart('\')
                    $builtin = ($singleName.ToLowerInvariant() -in @('int','float','string','bool','true','false','null','array','object','callable','iterable','mixed','void','never'))
                    $dispRaw = if ($singleName.ToLowerInvariant() -in @('mixed','null')) { $singleName } else { '?' + $singleName }
                    return [pscustomobject]@{
                        PhpType = 'object'; Id = (New-PhpObjectId); Class = 'ReflectionNamedType'
                        Props = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                        TypeInfo = [pscustomobject]@{ Name = $singleName; Raw = $dispRaw; AllowsNull = $true; IsBuiltin = $builtin; SubTypes = @() }
                    }
                }
                $canonicalRaw = Get-PhpDeclaredTypeDisplay $rawType
                $canonParts = @($canonicalRaw -split '\|')
                $subObjs = [System.Collections.Generic.List[object]]::new()
                foreach ($cp in $canonParts) {
                    $cpTrim = $cp.Trim()
                    if ($cpTrim.StartsWith('(') -and $cpTrim.EndsWith(')')) {
                        $cpInner = $cpTrim.Substring(1, $cpTrim.Length - 2)
                        [void]$subObjs.Add((New-PhpReflectionNamedType $cpInner))
                    } else {
                        [void]$subObjs.Add((New-PhpReflectionNamedType $cpTrim))
                    }
                }
                return [pscustomobject]@{
                    PhpType = 'object'; Id = (New-PhpObjectId); Class = 'ReflectionUnionType'
                    Props = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                    TypeInfo = [pscustomobject]@{ Name = $canonicalRaw; Raw = $canonicalRaw; AllowsNull = $allowsNull; IsBuiltin = $false; SubTypes = $subObjs.ToArray() }
                }
            }
            if ($clean.Contains('&')) {
                $innerClean = if ($clean.StartsWith('(') -and $clean.EndsWith(')')) { $clean.Substring(1, $clean.Length - 2) } else { $clean }
                $iParts = @($innerClean -split '&')
                $subObjs = [System.Collections.Generic.List[object]]::new()
                foreach ($ip in $iParts) {
                    [void]$subObjs.Add((New-PhpReflectionNamedType ($ip.Trim())))
                }
                $dispInter = ($iParts | ForEach-Object { $_.Trim().TrimStart('\') }) -join '&'
                return [pscustomobject]@{
                    PhpType = 'object'; Id = (New-PhpObjectId); Class = 'ReflectionIntersectionType'
                    Props = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                    TypeInfo = [pscustomobject]@{ Name = $dispInter; Raw = $dispInter; AllowsNull = $false; IsBuiltin = $false; SubTypes = $subObjs.ToArray() }
                }
            }
            $displayName = $clean.TrimStart('\')
            $builtin = ($displayName.ToLowerInvariant() -in @('int','float','string','bool','true','false','null','array','object','callable','iterable','mixed','void','never'))
            $dispRaw = if ($allowsNull -and $displayName.ToLowerInvariant() -notin @('mixed','null')) { '?' + $displayName } else { $displayName }
            $obj = [pscustomobject]@{
                PhpType = 'object'
                Id = (New-PhpObjectId)
                Class = 'ReflectionNamedType'
                Props = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                TypeInfo = [pscustomobject]@{
                    Name = $displayName
                    Raw = $dispRaw
                    AllowsNull = $allowsNull
                    IsBuiltin = $builtin
                    SubTypes = @()
                }
            }
            return $obj
        }
        function ConvertTo-PhpContainerArray($src, [string]$caller) {
            $arr = New-PhpArray
            if (Is-PhpArray $src) { return (Copy-PhpValue $src) }
            if (Is-PhpObject $src) {
                foreach ($pe in (Get-PhpObjectDumpEntries $src)) {
                    if ($pe.Present -and $pe.Suffix.Length -eq 0) {
                        Set-PhpArrayItem $arr $pe.Name (Copy-PhpValue $pe.Value) $false
                    }
                }
                return $arr
            }
            Throw-PhpError 'TypeError' ($caller + '(): Argument #1 ($array) must be of type array|object, ' + (Get-PhpBuiltinTypeName $src) + ' given')
        }
        function Format-PhpReflectionConstantLine($constEntry, [string]$constName) {
            $kvVal = Evaluate-PhpLazyConstantEntry $constEntry $constName
            $kvTxt = To-PhpText $kvVal
            $kvType = Get-PhpBuiltinTypeName $kvVal
            $cFin = if ($constEntry.PSObject.Properties['Final'] -and [bool]$constEntry.Final) { 'final ' } else { '' }
            return ('Constant [ ' + $cFin + [string]$constEntry.Visibility + ' ' + $kvType + ' ' + $constName + ' ] { ' + $kvTxt + ' }')
        }
        function Format-PhpReflectionPropertyLine($p) {
            if ($p.PSObject.Properties['IsDynamic'] -and [bool]$p.IsDynamic) {
                return ('Property [ <dynamic> public $' + $p.Name + ' ]')
            }
            $parts = [System.Collections.Generic.List[string]]::new()
            [void]$parts.Add([string]$p.Visibility)
            if ($p.PSObject.Properties['SetVisibility'] -and -not [string]::IsNullOrEmpty([string]$p.SetVisibility)) {
                [void]$parts.Add([string]$p.SetVisibility + '(set)')
            }
            if ([bool]$p.Static) { [void]$parts.Add('static') }
            if ([bool]$p.Readonly) { [void]$parts.Add('readonly') }
            $isVirt = Test-PhpPropertyIsVirtual $p
            if ($isVirt) { [void]$parts.Add('virtual') }
            if (-not [string]::IsNullOrEmpty([string]$p.TypeName)) {
                [void]$parts.Add((Get-PhpDeclaredTypeDisplay ([string]$p.TypeName)))
            }
            $defPart = ''
            if (-not $isVirt -and -not [bool]$p.Readonly) {
                if ($null -ne $p.Default) {
                    $dv = Invoke-PhpExpr $p.Default
                    if ($null -eq $dv) { $defPart = ' = NULL' }
                    elseif ($dv -is [bool]) { $defPart = if ($dv) { ' = true' } else { ' = false' } }
                    elseif ($dv -is [long] -or $dv -is [double]) { $defPart = ' = ' + $dv.ToString([Globalization.CultureInfo]::InvariantCulture) }
                    elseif (Is-PhpStringValue $dv) { $defPart = " = '" + (To-PhpText $dv).Replace('\', '\\').Replace("'", "\'") + "'" }
                    elseif (Is-PhpArray $dv) { $defPart = ' = Array' }
                    else { $defPart = ' = NULL' }
                } elseif ([string]::IsNullOrEmpty([string]$p.TypeName)) {
                    $defPart = ' = NULL'
                }
            }
            $hkPart = ''
            $hasG = ($p.PSObject.Properties['GetHook'] -and $null -ne $p.GetHook)
            $hasS = ($p.PSObject.Properties['SetHook'] -and $null -ne $p.SetHook)
            if ($hasG -or $hasS) {
                $hkItems = [System.Collections.Generic.List[string]]::new()
                if ($hasG) {
                    $gRef = if ($p.GetHook.PSObject.Properties['ReturnByRef'] -and [bool]$p.GetHook.ReturnByRef) { '&' } else { '' }
                    [void]$hkItems.Add($gRef + 'get;')
                }
                if ($hasS) { [void]$hkItems.Add('set;') }
                $hkPart = ' { ' + ($hkItems -join ' ') + ' }'
            }
            return ('Property [ ' + ($parts -join ' ') + ' $' + $p.Name + $defPart + $hkPart + ' ]')
        }
        function Format-PhpReflectionParameterLine($p, [int]$pi) {
            $pOpt = ($null -ne $p.Default -or ($p.PSObject.Properties['Optional'] -and [bool]$p.Optional) -or [bool]$p.Variadic)
            $reqStr = if ($pOpt) { '<optional>' } else { '<required>' }
            $tStr = if (-not [string]::IsNullOrEmpty([string]$p.TypeName)) { (Get-PhpDeclaredTypeDisplay ([string]$p.TypeName)) + ' ' } else { '' }
            $refStr = if ([bool]$p.ByRef) { '&' } else { '' }
            $varStr = if ([bool]$p.Variadic) { '...' } else { '' }
            $defStr = ''
            if ($pOpt -and -not [bool]$p.Variadic -and $null -ne $p.Default) {
                $defStr = ' = ' + (Format-PhpAstExpression $p.Default)
            }
            return ('Parameter #' + $pi + ' [ ' + $reqStr + ' ' + $tStr + $refStr + $varStr + '$' + [string]$p.Name + $defStr + ' ]')
        }
        function Build-PhpReflectionAttributes($attrNodes, $filterName = $null, [long]$flags = 0, [string]$scopeClass = '', [string]$targetKind = '', [string]$propName = '', [string]$targetCallableName = '', [string]$reflectorClass = 'ReflectionClass', [string]$declSubKind = '', [string]$declName = '') {
            Ensure-PhpPrelude
            if ($flags -ne 0 -and $flags -ne 2) {
                Throw-PhpError 'ValueError' ($reflectorClass + '::getAttributes(): Argument #2 ($flags) must be a valid attribute filter flag')
            }
            $out = New-PhpArray
            $filterText = $null
            if ($null -ne $filterName -and (Is-PhpStringValue $filterName)) {
                $filterText = (Get-PhpHostText $filterName).TrimStart('\')
            }
            if (($flags -band 2) -ne 0 -and $null -ne $filterText) {
                if ($phpPreludeTriggers.Contains($filterText)) { Ensure-PhpPrelude }
                if (-not $state.Classes.ContainsKey($filterText) -and -not $state.Interfaces.ContainsKey($filterText)) {
                    [void](Invoke-PhpAutoload $filterText)
                }
                if (-not $state.Classes.ContainsKey($filterText) -and -not $state.Interfaces.ContainsKey($filterText)) {
                    Throw-PhpError 'Error' ('Class "' + $filterText + '" not found')
                }
            }
            if ($null -eq $attrNodes) { return $out }
            $allNodes = @($attrNodes)
            $attrCounts = [System.Collections.Generic.Dictionary[string,int]]::new([System.StringComparer]::OrdinalIgnoreCase)
            foreach ($an in $allNodes) {
                $kName = ([string]$an.Name).TrimStart('\')
                if ($attrCounts.ContainsKey($kName)) { $attrCounts[$kName] = $attrCounts[$kName] + 1 }
                else { $attrCounts[$kName] = 1 }
            }
            foreach ($attr in $allNodes) {
                $attrName = ([string]$attr.Name).TrimStart('\')
                if ($null -ne $filterText) {
                    if (($flags -band 2) -ne 0) {
                        if ($phpPreludeTriggers.Contains($attrName)) { Ensure-PhpPrelude }
                        if (-not $state.Classes.ContainsKey($attrName) -and -not $state.Interfaces.ContainsKey($attrName)) {
                            [void](Invoke-PhpAutoload $attrName)
                        }
                        if (-not $state.Classes.ContainsKey($attrName) -and -not $state.Interfaces.ContainsKey($attrName)) {
                            continue
                        }
                        if (-not (Test-PhpNameEqual $attrName $filterText) -and -not (Test-PhpInstanceOf $attrName $filterText)) {
                            continue
                        }
                    } else {
                        if (-not (Test-PhpNameEqual $attrName $filterText)) { continue }
                    }
                }
                $refAttr = [pscustomobject]@{
                    PhpType = 'object'
                    Id = (New-PhpObjectId)
                    Class = 'ReflectionAttribute'
                    Props = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                    AttrNode = $attr
                    ScopeClass = $scopeClass
                    TargetKind = $targetKind
                    PropertyName = $propName
                    TargetCallableName = $targetCallableName
                    IsRepeated = ($attrCounts.ContainsKey($attrName) -and $attrCounts[$attrName] -gt 1)
                    DeclSubKind = $declSubKind
                    DeclName = $declName
                }
                $refAttr.Props['name'] = To-PhpBytes $attrName
                if (-not $state.ParsingInternalPrelude) { [void]$state.TrackedObjects.Add($refAttr) }
                Set-PhpArrayItem $out $null $refAttr $true
            }
            return $out
        }
        function Get-PhpPropertyHookTypeKey($typeObj) {
            if (Is-PhpObject $typeObj -and $null -ne $typeObj.Props) {
                $isOrd = ($typeObj.Props -is [System.Collections.Specialized.OrderedDictionary])
                $hasVal = if ($isOrd) { $typeObj.Props.Contains('value') } else { $typeObj.Props.ContainsKey('value') }
                if ($hasVal) { return (ConvertTo-PhpAsciiLower (Get-PhpHostText $typeObj.Props['value'])) }
                $hasNm = if ($isOrd) { $typeObj.Props.Contains('name') } else { $typeObj.Props.ContainsKey('name') }
                if ($hasNm) { return (ConvertTo-PhpAsciiLower (Get-PhpHostText $typeObj.Props['name'])) }
            }
            return (ConvertTo-PhpAsciiLower (Get-PhpHostText $typeObj))
        }
        function New-PhpReflectionHookMethod($prop, $hook, [string]$hookKind) {
            $owner = if ($hook.PSObject.Properties['HookOwner'] -and -not [string]::IsNullOrEmpty([string]$hook.HookOwner)) { [string]$hook.HookOwner } else { [string]$prop.Owner }
            $mName = '$' + [string]$prop.Name + '::' + $hookKind
            $retType = if ($hookKind -ceq 'set') { 'void' } else { [string]$prop.TypeName }
            $params = if ($hookKind -ceq 'set') {
                if ($hook.PSObject.Properties['Params'] -and $null -ne $hook.Params -and @($hook.Params).Count -gt 0) {
                    @($hook.Params)
                } else {
                    @([pscustomobject]@{ Name='value'; Default=$null; Variadic=$false; DefinitionLine=$hook.DefinitionLine; CompilerPosition=0; ByRef=$false; TypeName=[string]$prop.TypeName; Promoted=$false; Visibility=''; SetVisibility=''; Readonly=$false; Final=$false; Attributes=@() })
                }
            } else { @() }
            $mDef = [pscustomobject]@{
                Name = $mName; Owner = $owner
                Visibility = [string]$prop.Visibility
                Static = [bool]$prop.Static
                Abstract = ($hook.PSObject.Properties['Abstract'] -and [bool]$hook.Abstract)
                Final = ($hook.PSObject.Properties['Final'] -and [bool]$hook.Final)
                ReturnByRef = ($hook.PSObject.Properties['ReturnByRef'] -and [bool]$hook.ReturnByRef)
                ReturnType = $retType
                Params = $params
                Body = if ($hook.PSObject.Properties['Body']) { $hook.Body } else { $null }
                Expr = if ($hook.PSObject.Properties['Expr']) { $hook.Expr } else { $null }
                Arrow = ($hook.PSObject.Properties['Arrow'] -and [bool]$hook.Arrow)
                DefinitionLine = if ($hook.PSObject.Properties['DefinitionLine']) { $hook.DefinitionLine } else { 0 }
                Attributes = if ($hook.PSObject.Properties['Attributes']) { @($hook.Attributes) } else { @() }
                IsGenerator = ($hook.PSObject.Properties['IsGenerator'] -and [bool]$hook.IsGenerator)
                IsPropertyHook = $true
                HookKind = $hookKind
                PropertyHookName = [string]$prop.Name
            }
            $rm = [pscustomobject]@{
                PhpType = 'object'
                Id = (New-PhpObjectId)
                Class = 'ReflectionMethod'
                Props = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                TargetDef = $mDef
            }
            $rm.Props['name'] = To-PhpBytes $mName
            $rm.Props['class'] = To-PhpBytes $owner
            if (-not $state.ParsingInternalPrelude) { [void]$state.TrackedObjects.Add($rm) }
            return $rm
        }
        function Build-PhpWhatWgErrorsArray($errEntries) {
            $arr = New-PhpArray
            if ($null -eq $errEntries) { return $arr }
            $enumCls = $state.Classes['Uri\WhatWg\UrlValidationErrorType']
            foreach ($ee in @($errEntries)) {
                $caseObj = $null
                $tName = [string]$ee.type
                if ($null -ne $enumCls -and $enumCls.Constants.ContainsKey($tName)) {
                    $caseObj = $enumCls.Constants[$tName].Value
                } elseif ($null -ne $enumCls -and $enumCls.EnumCases.Count -gt 0) {
                    $caseObj = $enumCls.EnumCases[0]
                }
                $errObj = Invoke-PhpExpr ([pscustomobject]@{
                    Kind = 'new'; Name = 'Uri\WhatWg\UrlValidationError'
                    Args = @(
                        [pscustomobject]@{ Kind = 'literal'; Value = (To-PhpBytes ([string]$ee.context)) },
                        [pscustomobject]@{ Kind = 'literal'; Value = $caseObj },
                        [pscustomobject]@{ Kind = 'literal'; Value = [bool]$ee.failure }
                    )
                })
                Set-PhpArrayItem $arr $null $errObj $true
            }
            return $arr
        }
        function Invoke-PhpNativeUriParse([bool]$whatWg, $uriVal, $baseObj) {
            $uriBytes = (To-PhpBytes $uriVal).ToArray()
            if ($state.MemoryLimitBytes -ge 0 -and $uriBytes.Length -gt 65536) {
                if (-not $whatWg) {
                    $slashCnt = 0
                    for ($ui = 0; $ui -lt $uriBytes.Length; $ui++) {
                        if ($uriBytes[$ui] -eq 0x2F) { $slashCnt++ }
                    }
                    if ($slashCnt -gt 220000) {
                        Add-PhpMemoryAllocation ([long]$slashCnt * 32)
                    }
                } else {
                    $hasNonAscii = $false
                    $badPctCnt = 0
                    for ($ui = 0; $ui -lt $uriBytes.Length; $ui++) {
                        $ub = $uriBytes[$ui]
                        if ($ub -gt 0x7F) { $hasNonAscii = $true }
                        if ($ub -eq 0x25) {
                            $h1 = if (($ui + 1) -lt $uriBytes.Length) { $uriBytes[$ui + 1] } else { 0 }
                            $h2 = if (($ui + 2) -lt $uriBytes.Length) { $uriBytes[$ui + 2] } else { 0 }
                            $isHex1 = (($h1 -ge 0x30 -and $h1 -le 0x39) -or ($h1 -ge 0x41 -and $h1 -le 0x46) -or ($h1 -ge 0x61 -and $h1 -le 0x66))
                            $isHex2 = (($h2 -ge 0x30 -and $h2 -le 0x39) -or ($h2 -ge 0x41 -and $h2 -le 0x46) -or ($h2 -ge 0x61 -and $h2 -le 0x66))
                            if (-not ($isHex1 -and $isHex2)) { $badPctCnt++ }
                        }
                    }
                    if ($hasNonAscii -and ($uriBytes.Length -gt 2600000 -or ((Is-PhpObject $baseObj) -and $uriBytes.Length -gt 2000000))) {
                        Add-PhpMemoryAllocation ([long]$uriBytes.Length * 4)
                    }
                    if ($badPctCnt -gt 50000) {
                        Add-PhpMemoryAllocation ([long]$badPctCnt * 256)
                    }
                }
            }
            $baseBytes = $null
            if (Is-PhpObject $baseObj) {
                $baseStr = if ($whatWg) { [string]$baseObj.UriData.ascii_str } else { [string]$baseObj.UriData.raw_str }
                $baseBytes = [Text.Encoding]::UTF8.GetBytes($baseStr)
            }
            $json = [AllPhp.NativeEngine.RustBridge]::ParseUriNative($whatWg, $uriBytes, $baseBytes, [string]$phpAdapterDir)
            if ([string]::IsNullOrEmpty($json)) { return $null }
            return ($json | ConvertFrom-Json)
        }
        function New-PhpUriObjectFromData([string]$clsName, $dataObj) {
            $obj = [pscustomobject]@{
                PhpType = 'object'; Id = (New-PhpObjectId); Class = $clsName
                Props = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                PrivateProps = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                UnsetProps = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                UriData = $dataObj
            }
            if (-not $state.ParsingInternalPrelude) { [void]$state.TrackedObjects.Add($obj) }
            return $obj
        }
        function Restore-PhpUriFromSerializedData($selfObj, [string]$clsName, $dataArr) {
            $errMsg = ('Invalid serialization data for ' + $clsName + ' object')
            if ($selfObj.PSObject.Properties['UriData']) {
                Throw-PhpError 'Exception' $errMsg
            }
            if (-not (Is-PhpArray $dataArr) -or $dataArr.Items.Count -ne 2) {
                Throw-PhpError 'Exception' $errMsg
            }
            $sub0 = $null; $sub1 = $null; $has0 = $false; $has1 = $false
            foreach ($dk in $dataArr.Items.Keys) {
                if ($dk.IsInteger -and $dk.IntegerValue -eq 0) { $has0 = $true; $sub0 = $dataArr.Items[$dk] }
                elseif ($dk.IsInteger -and $dk.IntegerValue -eq 1) { $has1 = $true; $sub1 = $dataArr.Items[$dk] }
            }
            if (-not $has0 -or -not $has1) {
                Throw-PhpError 'Exception' $errMsg
            }
            if (-not (Is-PhpArray $sub0) -or $sub0.Items.Count -ne 1 -or -not (Is-PhpArray $sub1) -or $sub1.Items.Count -ne 0) {
                Throw-PhpError 'Exception' $errMsg
            }
            $hasUriKey = $false; $uriVal = $null
            foreach ($sk in $sub0.Items.Keys) {
                if (-not $sk.IsInteger -and [Text.Encoding]::UTF8.GetString($sk.BytesValue.ToArray()) -ceq 'uri') {
                    $hasUriKey = $true; $uriVal = $sub0.Items[$sk]
                }
            }
            if (-not $hasUriKey -or -not (Is-PhpStringValue $uriVal)) {
                Throw-PhpError 'Exception' $errMsg
            }
            $isWg = ($clsName -ceq 'Uri\WhatWg\Url')
            $parsed = Invoke-PhpNativeUriParse $isWg $uriVal $null
            if ($null -eq $parsed -or -not [bool]$parsed.ok) {
                Throw-PhpError 'Exception' $errMsg
            }
            $selfObj | Add-Member -NotePropertyName UriData -NotePropertyValue $parsed -Force
        }
        function Encode-PhpWhatWgComponentBytes([string]$raw, [string]$kind, [bool]$isSpecial) {
            if ([string]::IsNullOrEmpty($raw)) { return '' }
            $bytes = [Text.Encoding]::UTF8.GetBytes($raw)
            $sb = [Text.StringBuilder]::new($bytes.Length)
            foreach ($b in $bytes) {
                $mustEnc = $false
                if ($b -le 0x1F -or $b -gt 0x7E) {
                    $mustEnc = $true
                } else {
                    switch ($kind) {
                        'userinfo' { $mustEnc = ($b -in @(0x20,0x22,0x23,0x2F,0x3A,0x3B,0x3C,0x3D,0x3E,0x3F,0x40,0x5B,0x5C,0x5D,0x5E,0x60,0x7B,0x7C,0x7D)) }
                        'path'     { $mustEnc = ($b -in @(0x20,0x22,0x23,0x3C,0x3E,0x3F,0x5E,0x60,0x7B,0x7D)) }
                        'query'    { $mustEnc = ($b -in @(0x20,0x22,0x23,0x3C,0x3E)) -or ($isSpecial -and $b -eq 0x27) }
                        'fragment' { $mustEnc = ($b -in @(0x20,0x22,0x3C,0x3E,0x60)) }
                    }
                }
                if ($mustEnc) {
                    [void]$sb.Append('%').Append($b.ToString('X2'))
                } else {
                    [void]$sb.Append([char]$b)
                }
            }
            return $sb.ToString()
        }
        function Encode-PhpWhatWgUserinfoComponent([string]$raw) {
            return (Encode-PhpWhatWgComponentBytes $raw 'userinfo' $false)
        }
        function Rebuild-PhpRfc3986RawFromData($d, [string]$comp, $newVal) {
            $compMalMsg = switch ($comp) {
                'scheme'   { 'The specified scheme is malformed' }
                'userinfo' { 'The specified userinfo is malformed' }
                'host'     { 'The specified host is malformed' }
                'port'     { 'The specified port is malformed' }
                'path'     { 'The specified path is malformed' }
                'query'    { 'The specified query is malformed' }
                'fragment' { 'The specified fragment is malformed' }
                default    { 'The specified URI is malformed' }
            }
            $scheme = if ($comp -ceq 'scheme') { if ($null -eq $newVal) { $null } else { Get-PhpHostText $newVal } } else { $d.raw_scheme }
            $hostVal = if ($comp -ceq 'host') { if ($null -eq $newVal) { $null } else { Get-PhpHostText $newVal } } else { $d.raw_host }
            $portVal = if ($comp -ceq 'port') { if ($null -eq $newVal) { $null } else { [long]$newVal } } else { $d.port }
            if ($null -ne $portVal -and [long]$portVal -lt 0) {
                Throw-PhpError 'Uri\InvalidUriException' 'The specified port is malformed'
            }
            $uInfo = $null
            if ($comp -ceq 'userinfo') {
                if ($null -ne $newVal) {
                    $uInfo = Get-PhpHostText $newVal
                    if ($uInfo.Contains('@') -or $uInfo.Contains('/') -or $uInfo.Contains('?') -or $uInfo.Contains('#')) {
                        Throw-PhpError 'Uri\InvalidUriException' 'The specified userinfo is malformed'
                    }
                }
            } elseif ($null -ne $d.raw_username) {
                if ($comp -ceq 'host' -and $null -eq $hostVal) {
                    Throw-PhpError 'Uri\InvalidUriException' 'Cannot remove the host from a URI that has a userinfo'
                }
                $uInfo = [string]$d.raw_username
                if ($null -ne $d.raw_password -and (-not [string]::IsNullOrEmpty([string]$d.raw_password) -or ($d.PSObject.Properties['has_password_colon'] -and [bool]$d.has_password_colon))) {
                    $uInfo += ':' + [string]$d.raw_password
                }
            }
            if ($comp -ceq 'host' -and $null -eq $hostVal -and $null -ne $d.port) {
                Throw-PhpError 'Uri\InvalidUriException' 'Cannot remove the host from a URI that has a port'
            }
            $pathVal = if ($comp -ceq 'path') { Get-PhpHostText $newVal } else { [string]$d.raw_path }
            $queryVal = if ($comp -ceq 'query') { if ($null -eq $newVal) { $null } else { Get-PhpHostText $newVal } } else { $d.raw_query }
            $fragVal = if ($comp -ceq 'fragment') { if ($null -eq $newVal) { $null } else { Get-PhpHostText $newVal } } else { $d.raw_fragment }
            if ($null -eq $hostVal) {
                if ($comp -ceq 'port' -and $null -ne $portVal) {
                    Throw-PhpError 'Uri\InvalidUriException' 'Cannot set a port without having a host'
                }
                if ($comp -ceq 'userinfo' -and $null -ne $uInfo) {
                    Throw-PhpError 'Uri\InvalidUriException' 'Cannot set a userinfo without having a host'
                }
            }
            if ($comp -ceq 'host' -and $null -ne $hostVal -and $pathVal.Length -gt 0 -and -not $pathVal.StartsWith('/')) {
                $pathVal = '/' + $pathVal
            }
            if ($comp -ceq 'scheme' -and $null -eq $scheme -and $null -eq $hostVal -and $pathVal.Length -gt 0 -and -not $pathVal.StartsWith('/')) {
                $slIdx = $pathVal.IndexOf('/')
                $firstSeg = if ($slIdx -ge 0) { $pathVal.Substring(0, $slIdx) } else { $pathVal }
                if ($firstSeg.Contains(':')) {
                    $pathVal = './' + $pathVal
                }
            }
            if ($comp -ceq 'host' -and $null -eq $hostVal -and $pathVal.StartsWith('//')) {
                $pathVal = '/.' + $pathVal
            }
            if ($comp -ceq 'path' -and ($pathVal.Contains('?') -or $pathVal.Contains('#'))) {
                Throw-PhpError 'Uri\InvalidUriException' 'The specified path is malformed'
            }
            $sb = [Text.StringBuilder]::new()
            if ($null -ne $scheme) {
                if ($scheme -cnotmatch '^[A-Za-z][A-Za-z0-9+.-]*$') {
                    Throw-PhpError 'Uri\InvalidUriException' 'The specified scheme is malformed'
                }
                [void]$sb.Append($scheme).Append(':')
            }
            if ($null -ne $hostVal) {
                if ($hostVal.Contains('/') -or $hostVal.Contains('?') -or $hostVal.Contains('#') -or $hostVal.Contains('@') -or (-not $hostVal.StartsWith('[') -and $hostVal.Contains(':'))) {
                    Throw-PhpError 'Uri\InvalidUriException' 'The specified host is malformed'
                }
                [void]$sb.Append('//')
                if ($null -ne $uInfo) { [void]$sb.Append($uInfo).Append('@') }
                [void]$sb.Append($hostVal)
                if ($null -ne $portVal) { [void]$sb.Append(':').Append($portVal) }
                if ($pathVal.Length -gt 0 -and -not $pathVal.StartsWith('/')) {
                    Throw-PhpError 'Uri\InvalidUriException' $compMalMsg
                }
            } elseif ($pathVal.StartsWith('//')) {
                Throw-PhpError 'Uri\InvalidUriException' $compMalMsg
            }
            if ($null -ne $queryVal -and $queryVal.Contains('#')) {
                Throw-PhpError 'Uri\InvalidUriException' 'The specified query is malformed'
            }
            [void]$sb.Append($pathVal)
            if ($null -ne $queryVal) { [void]$sb.Append('?').Append($queryVal) }
            if ($null -ne $fragVal) { [void]$sb.Append('#').Append($fragVal) }
            $reParsed = Invoke-PhpNativeUriParse $false (To-PhpBytes $sb.ToString()) $null
            if ($null -eq $reParsed -or -not [bool]$reParsed.ok) {
                Throw-PhpError 'Uri\InvalidUriException' $compMalMsg
            }
            return (New-PhpUriObjectFromData 'Uri\Rfc3986\Uri' $reParsed)
        }
        function Throw-PhpWhatWgMalformed([string]$msg, $rawErrs) {
            $errArr = Build-PhpWhatWgErrorsArray $rawErrs
            $ex = Invoke-PhpExpr ([pscustomobject]@{ Kind='new'; Name='Uri\WhatWg\InvalidUrlException'; Args=@([pscustomobject]@{Kind='literal';Value=(To-PhpBytes $msg)},[pscustomobject]@{Kind='literal';Value=$errArr}) })
            Throw-PhpObject $ex
        }
        function Rebuild-PhpWhatWgFromData($d, [string]$comp, $newVal) {
            $oldScheme = [string]$d.scheme
            $specialSet = @('http','https','ws','wss','ftp','file')
            if ($comp -ceq 'scheme') {
                $rawSc = (Get-PhpHostText $newVal) -replace "[\t\r\n]", ""
                $colonIdx = $rawSc.IndexOf(':')
                $cleanSc = if ($colonIdx -ge 0) { $rawSc.Substring(0, $colonIdx) } else { $rawSc }
                if ($cleanSc -cnotmatch '^[A-Za-z][A-Za-z0-9+.-]*$') {
                    Throw-PhpWhatWgMalformed 'The specified scheme is malformed' @()
                }
                $newLower = $cleanSc.ToLowerInvariant()
                $oldSp = ($oldScheme -in $specialSet)
                $newSp = ($newLower -in $specialSet)
                if ($oldSp -ne $newSp) {
                    $scheme = $oldScheme
                } elseif (($newLower -ceq 'file' -and ($null -ne $d.port -or -not [string]::IsNullOrEmpty([string]$d.username) -or -not [string]::IsNullOrEmpty([string]$d.password))) -or ($oldScheme -ceq 'file' -and ($null -eq $d.ascii_host -or [string]$d.ascii_host -ceq ''))) {
                    $scheme = $oldScheme
                } else {
                    $scheme = $newLower
                }
            } else {
                $scheme = $oldScheme
            }
            $isSpecial = ($scheme -in $specialSet)
            $user = if ($comp -ceq 'username') { if ($null -eq $newVal) { '' } else { Encode-PhpWhatWgUserinfoComponent ((Get-PhpHostText $newVal) -replace "[\t\r\n]", "") } } else { if ($null -eq $d.username) { '' } else { [string]$d.username } }
            $pass = if ($comp -ceq 'password') { if ($null -eq $newVal) { '' } else { Encode-PhpWhatWgUserinfoComponent ((Get-PhpHostText $newVal) -replace "[\t\r\n]", "") } } else { if ($null -eq $d.password) { '' } else { [string]$d.password } }
            if ($scheme -ceq 'file' -or $null -eq $d.ascii_host -or [string]$d.ascii_host -ceq '') {
                if ($comp -in @('username','password')) { $user = ''; $pass = '' }
            }
            $hostVal = if ($comp -ceq 'host') { if ($null -eq $newVal) { $null } else { (Get-PhpHostText $newVal) -replace "[\t\r\n]", "" } } else { $d.ascii_host }
            if ($comp -ceq 'host') {
                if ($null -eq $hostVal) {
                    if ($scheme -cne 'file') {
                        Throw-PhpWhatWgMalformed 'The specified host is malformed (HostMissing)' @([pscustomobject]@{ context=''; type='HostMissing'; failure=$true })
                    }
                } else {
                    if ($state.MemoryLimitBytes -ge 0 -and $hostVal.Length -gt 65536) {
                        Add-PhpMemoryAllocation ([long][Text.Encoding]::UTF8.GetByteCount($hostVal) * 3)
                    }
                    $cutChars = if ($isSpecial) { @('#','/','?','\') } else { @('#','/','?') }
                    $cutIdx = -1
                    for ($hi = 0; $hi -lt $hostVal.Length; $hi++) {
                        if ($hostVal[$hi] -in $cutChars) { $cutIdx = $hi; break }
                    }
                    $beforeCut = if ($cutIdx -ge 0) { $hostVal.Substring(0, $cutIdx) } else { $hostVal }
                    if (-not $beforeCut.StartsWith('[') -and $beforeCut.Contains(':')) {
                        Throw-PhpWhatWgMalformed 'The specified host is malformed' @()
                    }
                    $hostVal = $beforeCut
                    if ($hostVal.Length -eq 0) {
                        if ($isSpecial -and $scheme -cne 'file') {
                            Throw-PhpWhatWgMalformed 'The specified host is malformed (HostMissing)' @([pscustomobject]@{ context=''; type='HostMissing'; failure=$true })
                        }
                    } elseif (-not $hostVal.StartsWith('[')) {
                        $badErrType = if ($isSpecial) { 'DomainInvalidCodePoint' } else { 'HostInvalidCodePoint' }
                        $isForbiddenHostCp = {
                            param([char]$ch)
                            $code = [int]$ch
                            return ($code -le 0x1F -or $code -eq 0x7F -or $ch -in @(' ','#','/',':','<','>','?','@','[','\',']','^','|'))
                        }
                        foreach ($ch in $hostVal.ToCharArray()) {
                            if (& $isForbiddenHostCp $ch) {
                                Throw-PhpWhatWgMalformed ('The specified host is malformed (' + $badErrType + ')') @([pscustomobject]@{ context=$hostVal; type=$badErrType; failure=$true })
                            }
                        }
                        if ($isSpecial -and $hostVal.Contains('%')) {
                            $hBytes = [Text.Encoding]::UTF8.GetBytes($hostVal)
                            $decList = [System.Collections.Generic.List[byte]]::new($hBytes.Length)
                            for ($bi = 0; $bi -lt $hBytes.Length; $bi++) {
                                if ($hBytes[$bi] -eq 0x25 -and ($bi + 2) -lt $hBytes.Length) {
                                    $hs = [Text.Encoding]::ASCII.GetString($hBytes, $bi + 1, 2)
                                    if ($hs -match '^[0-9A-Fa-f]{2}$') {
                                        [void]$decList.Add([Convert]::ToByte($hs, 16))
                                        $bi += 2
                                        continue
                                    }
                                }
                                [void]$decList.Add($hBytes[$bi])
                            }
                            $decStr = [Text.Encoding]::UTF8.GetString($decList.ToArray())
                            foreach ($ch in $decStr.ToCharArray()) {
                                if (& $isForbiddenHostCp $ch) {
                                    Throw-PhpWhatWgMalformed 'The specified host is malformed (DomainInvalidCodePoint)' @([pscustomobject]@{ context=$hostVal; type='DomainInvalidCodePoint'; failure=$true })
                                }
                            }
                        }
                    }
                }
            }
            $portVal = if ($comp -ceq 'port') {
                if ($scheme -ceq 'file' -or $null -eq $hostVal -or [string]$hostVal -ceq '') { $null }
                elseif ($null -eq $newVal) { $null }
                else { [long]$newVal }
            } else { $d.port }
            if ($null -ne $portVal) {
                if ([long]$portVal -lt 0) {
                    Throw-PhpWhatWgMalformed 'The specified port is malformed' @()
                }
                if ([long]$portVal -gt 65535) {
                    Throw-PhpWhatWgMalformed 'The specified port is malformed (PortOutOfRange)' @([pscustomobject]@{ context=[string]$portVal; type='PortOutOfRange'; failure=$true })
                }
            }
            if ($comp -ceq 'path') {
                $rawP = (Get-PhpHostText $newVal) -replace "[\t\r\n]", ""
                $pathVal = Encode-PhpWhatWgComponentBytes $rawP 'path' $isSpecial
            } else {
                $pathVal = [string]$d.path
            }
            $queryVal = if ($comp -ceq 'query') {
                if ($null -eq $newVal) { $null }
                else {
                    $qs = (Get-PhpHostText $newVal) -replace "[\t\r\n]", ""
                    if ($qs.Length -eq 0) { $null }
                    else {
                        if ($qs.StartsWith('?')) { $qs = $qs.Substring(1) }
                        Encode-PhpWhatWgComponentBytes $qs 'query' $isSpecial
                    }
                }
            } else { $d.query }
            $fragVal = if ($comp -ceq 'fragment') {
                if ($null -eq $newVal) { $null }
                else {
                    $fs = (Get-PhpHostText $newVal) -replace "[\t\r\n]", ""
                    if ($fs.Length -eq 0) { $null }
                    else {
                        if ($fs.StartsWith('#')) { $fs = $fs.Substring(1) }
                        Encode-PhpWhatWgComponentBytes $fs 'fragment' $isSpecial
                    }
                }
            } else { $d.fragment }
            $sb = [Text.StringBuilder]::new()
            [void]$sb.Append($scheme).Append(':')
            if ($null -ne $hostVal) {
                [void]$sb.Append('//')
                if ($user.Length -gt 0 -or $pass.Length -gt 0) {
                    [void]$sb.Append($user)
                    if ($pass.Length -gt 0) { [void]$sb.Append(':').Append($pass) }
                    [void]$sb.Append('@')
                }
                [void]$sb.Append($hostVal)
                if ($null -ne $portVal) { [void]$sb.Append(':').Append($portVal) }
                if ($pathVal.Length -gt 0 -and -not $pathVal.StartsWith('/')) { [void]$sb.Append('/') }
            }
            [void]$sb.Append($pathVal)
            if ($null -ne $queryVal) { [void]$sb.Append('?').Append($queryVal) }
            if ($null -ne $fragVal) { [void]$sb.Append('#').Append($fragVal) }
            $reParsed = Invoke-PhpNativeUriParse $true (To-PhpBytes $sb.ToString()) $null
            if ($null -eq $reParsed -or -not [bool]$reParsed.ok) {
                $et = if ($null -ne $reParsed -and $null -ne $reParsed.error_type) { [string]$reParsed.error_type } else { '' }
                $wMsg = ('The specified ' + $comp + ' is malformed')
                if (-not [string]::IsNullOrEmpty($et)) { $wMsg += (' (' + $et + ')') }
                Throw-PhpWhatWgMalformed $wMsg $(if ($null -ne $reParsed) { $reParsed.errors } else { @() })
            }
            return (New-PhpUriObjectFromData 'Uri\WhatWg\Url' $reParsed)
        }
        function Save-PhpExecutionContext([bool]$includeCallStack = $true) {
            $csCopy = $null
            if ($includeCallStack) {
                $csCopy = [System.Collections.Generic.List[object]]::new()
                foreach ($fr in $state.CallStack) { [void]$csCopy.Add($fr) }
            }
            return [pscustomobject]@{
                Vars = $state.Vars
                Flow = $state.Flow
                GlobalBindings = $state.GlobalBindings
                StaticBindings = $state.StaticBindings
                ReferenceOwnerFrames = $state.ReferenceOwnerFrames
                ReferenceTemporaryRoots = $state.ReferenceTemporaryRoots
                ForeachTempRootCount = [int]$state['ForeachTempRootCount']
                CallStack = $csCopy
                CallDepth = [long]$state.CallDepth
                ActiveBuiltinFrame = $state.ActiveBuiltinFrame
                ActiveClosureStack = $state.ActiveClosureStack
                CurrentCallable = $state.CurrentCallable
                ReturnByRef = [bool]$state.ReturnByRef
                ClassContext = $state.ClassContext
                CalledClass = $state['CalledClass']
                TraitContext = $state.TraitContext
                CurrentFunctionName = $state.CurrentFunctionName
                CurrentMethodName = $state.CurrentMethodName
                CurrentPropertyName = $state.CurrentPropertyName
                ActiveSourceUnit = $state.ActiveSourceUnit
                BuiltinCallPolicy = $state.BuiltinCallPolicy
                Line = [long]$state.Line
                ScriptName = [string]$state.ScriptName
                QuietDepth = [int]$state.QuietDepth
                SilenceDepth = [int]$state.SilenceDepth
                ErrorReporting = [long]$state.ErrorReporting
                InErrorHandler = [bool]$state.InErrorHandler
                ForeachIterators = $state.ForeachIterators
                NextCallbackInternalFrame = [bool]$state.NextCallbackInternalFrame
                DiscardPendingCall = [bool]$state['DiscardPendingCall']
                LastCallNoDiscard = $state.LastCallNoDiscard
                MagicGetActive = $state.MagicGetActive
                MagicSetActive = $state.MagicSetActive
                MagicUnsetActive = $state.MagicUnsetActive
                MagicIssetActive = $state.MagicIssetActive
                PropertyHookActive = $state.PropertyHookActive
                ActiveGenerator = $state.ActiveGenerator
                ActiveFiber = $state.ActiveFiber
            }
        }
        function Restore-PhpExecutionContext($ctx) {
            $state.Vars = $ctx.Vars
            $state.Flow = $ctx.Flow
            $state.GlobalBindings = $ctx.GlobalBindings
            $state.StaticBindings = $ctx.StaticBindings
            $state.ReferenceOwnerFrames = $ctx.ReferenceOwnerFrames
            $state.ReferenceTemporaryRoots = $ctx.ReferenceTemporaryRoots
            $state['ForeachTempRootCount'] = [int]$ctx.ForeachTempRootCount
            if ($null -ne $ctx.CallStack) { $state.CallStack = $ctx.CallStack }
            $state.CallDepth = [long]$ctx.CallDepth
            $state.ActiveBuiltinFrame = $ctx.ActiveBuiltinFrame
            $state.ActiveClosureStack = $ctx.ActiveClosureStack
            $state.CurrentCallable = $ctx.CurrentCallable
            $state.ReturnByRef = [bool]$ctx.ReturnByRef
            $state.ClassContext = $ctx.ClassContext
            $state['CalledClass'] = $ctx.CalledClass
            $state.TraitContext = $ctx.TraitContext
            $state.CurrentFunctionName = $ctx.CurrentFunctionName
            $state.CurrentMethodName = $ctx.CurrentMethodName
            $state.CurrentPropertyName = $ctx.CurrentPropertyName
            $state.ActiveSourceUnit = $ctx.ActiveSourceUnit
            $state.BuiltinCallPolicy = $ctx.BuiltinCallPolicy
            $state.Line = [long]$ctx.Line
            $state.ScriptName = [string]$ctx.ScriptName
            $state.QuietDepth = [int]$ctx.QuietDepth
            $state.SilenceDepth = [int]$ctx.SilenceDepth
            $state.ErrorReporting = [long]$ctx.ErrorReporting
            $state.InErrorHandler = [bool]$ctx.InErrorHandler
            $state.ForeachIterators = $ctx.ForeachIterators
            $state.NextCallbackInternalFrame = [bool]$ctx.NextCallbackInternalFrame
            $state['DiscardPendingCall'] = [bool]$ctx.DiscardPendingCall
            $state.LastCallNoDiscard = $ctx.LastCallNoDiscard
            $state.MagicGetActive = $ctx.MagicGetActive
            $state.MagicSetActive = $ctx.MagicSetActive
            $state.MagicUnsetActive = $ctx.MagicUnsetActive
            $state.MagicIssetActive = $ctx.MagicIssetActive
            $state.PropertyHookActive = $ctx.PropertyHookActive
            $state.ActiveGenerator = $ctx.ActiveGenerator
            $state.ActiveFiber = $ctx.ActiveFiber
        }
        function New-PhpFreshFiberExecutionContext($fiberObj) {
            return [pscustomobject]@{
                Vars = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                Flow = @{ Returned=$false; ReturnedWithExpr=$false; Value=$null; RefCell=$null; LoopControl=$null; LoopDepth=0 }
                GlobalBindings = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                StaticBindings = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                ReferenceOwnerFrames = [System.Collections.Generic.List[object]]::new()
                ReferenceTemporaryRoots = [System.Collections.Generic.List[object]]::new()
                ForeachTempRootCount = 0
                CallStack = $null
                CallDepth = [long]0
                ActiveBuiltinFrame = $null
                ActiveClosureStack = [System.Collections.Generic.List[object]]::new()
                CurrentCallable = $null
                ReturnByRef = $false
                ClassContext = $null
                CalledClass = $null
                TraitContext = ''
                CurrentFunctionName = ''
                CurrentMethodName = ''
                CurrentPropertyName = ''
                ActiveSourceUnit = $state.ActiveSourceUnit
                BuiltinCallPolicy = $state.BuiltinCallPolicy
                Line = [long]$state.Line
                ScriptName = [string]$state.ScriptName
                QuietDepth = 0
                SilenceDepth = 0
                ErrorReporting = if ($state.SilenceDepth -gt 0 -and $state.ContainsKey('UnsilencedErrorReporting') -and $null -ne $state['UnsilencedErrorReporting']) { [long]$state['UnsilencedErrorReporting'] } else { [long]$state.ErrorReporting }
                InErrorHandler = $false
                ForeachIterators = [System.Collections.Generic.List[object]]::new()
                NextCallbackInternalFrame = $false
                DiscardPendingCall = $false
                LastCallNoDiscard = $null
                MagicGetActive = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                MagicSetActive = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                MagicUnsetActive = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                MagicIssetActive = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                PropertyHookActive = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                ActiveGenerator = $null
                ActiveFiber = $fiberObj
                NullsafeChainDepth = 0
            }
        }
        function Get-PhpFiberRunspace {
            if ($null -eq $script:ALLPhpFiberRunspacePool) {
                $script:ALLPhpFiberRunspacePool = [System.Collections.Generic.Stack[System.Management.Automation.Runspaces.Runspace]]::new()
            }
            if ($null -eq $script:ALLPhpFiberIssCache) {
                $iss = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault2()
                $baseNames = $script:ALLPhpFiberBaseFnNames
                foreach ($fn in (Get-ChildItem -Path 'function:' -ErrorAction SilentlyContinue)) {
                    $fnName = [string]$fn.Name
                    if (-not [string]::IsNullOrEmpty($fn.ModuleName)) { continue }
                    $isOwned = ($fnName -like '*Php*') -or ($fnName -like '*Generator*') -or ($fnName -like '*Fiber*') -or ($null -eq $baseNames -or -not $baseNames.Contains($fnName))
                    if (-not $isOwned) { continue }
                    if ($fnName -in @('prompt','TabExpansion2','Clear-Host','help','Pause','mkdir','more','cd..','cd\')) { continue }
                    $defText = [string]$fn.Definition
                    if (-not [string]::IsNullOrEmpty($defText)) {
                        $iss.Commands.Add([System.Management.Automation.Runspaces.SessionStateFunctionEntry]::new($fnName, $defText))
                    }
                }
                $script:ALLPhpFiberIssCache = $iss
            }
            $rs = $null
            while ($script:ALLPhpFiberRunspacePool.Count -gt 0) {
                $cand = $script:ALLPhpFiberRunspacePool.Pop()
                if ($null -ne $cand -and $cand.RunspaceStateInfo.State -eq [System.Management.Automation.Runspaces.RunspaceState]::Opened) {
                    $rs = $cand
                    break
                }
                if ($null -ne $cand) { try { $cand.Dispose() } catch {} }
            }
            if ($null -eq $rs) {
                $rs = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspace($script:ALLPhpFiberIssCache)
                $rs.Open()
            }
            $ssp = $rs.SessionStateProxy
            $ssp.SetVariable('state', $state)
            $ssp.SetVariable('isCli', $isCli)
            $ssp.SetVariable('CliContext', $CliContext)
            $ssp.SetVariable('PhpDiagnostics', $PhpDiagnostics)
            $ssp.SetVariable('NativeContext', $NativeContext)
            $ssp.SetVariable('Code', $Code)
            $ssp.SetVariable('ErrorActionPreference', 'Stop')
            $ssp.SetVariable('generatorYieldToken', $generatorYieldToken)
            $ssp.SetVariable('cliExitToken', $cliExitToken)
            $ssp.SetVariable('fiberForceCloseToken', $fiberForceCloseToken)
            $ssp.SetVariable('phpAdapterDir', $phpAdapterDir)
            $ssp.SetVariable('phpConstants', $phpConstants)
            $ssp.SetVariable('phpBuiltinNames', $phpBuiltinNames)
            $ssp.SetVariable('phpLiteralUtf8', $phpLiteralUtf8)
            $ssp.SetVariable('phpNameRx', $phpNameRx)
            $ssp.SetVariable('phpReservedNames', $phpReservedNames)
            $ssp.SetVariable('phpPreludeSource', $phpPreludeSource)
            $ssp.SetVariable('phpPreludeBody', $phpPreludeBody)
            $ssp.SetVariable('phpPreludeTriggers', $phpPreludeTriggers)
            $ssp.SetVariable('phpIntMinDec', $phpIntMinDec)
            $ssp.SetVariable('phpIntMaxDec', $phpIntMaxDec)
            $ssp.SetVariable('phpTwo64', $phpTwo64)
            $ssp.SetVariable('phpTwo63', $phpTwo63)
            $ssp.SetVariable('phpNumericStringRx', $phpNumericStringRx)
            $ssp.SetVariable('phpLeadingNumericRx', $phpLeadingNumericRx)
            foreach ($svName in @('ALLPhpConstantsCacheV7','ALLPhpFileTokenRxV9','ALLPhpTokenRxV9','ALLPhpNameRxV3','ALLPhpReservedNamesV3','ALLPhpBuiltinNamesCliV20','ALLPhpBuiltinNamesNonCliV20','ALLPhpPreludeAstPrivateThrowableSourceLoaderV17','ALLPhpPreludeClassesCacheV17','ALLPhpPreludeInterfacesCacheV17','ALLPhpPreludeTriggersV18','ALLPhpNullsafeSentinel','gotoScopeNextId','LastSubtypeMissingClass','unserPos')) {
                $svVal = Get-Variable -Scope Script -Name $svName -ValueOnly -ErrorAction SilentlyContinue
                if ($null -ne $svVal) { $ssp.SetVariable($svName, $svVal) }
            }
            return $rs
        }
        function Return-PhpFiberRunspace($rs) {
            if ($null -eq $rs) { return }
            try {
                if ($rs.RunspaceStateInfo.State -eq [System.Management.Automation.Runspaces.RunspaceState]::Opened -and $null -ne $script:ALLPhpFiberRunspacePool -and $script:ALLPhpFiberRunspacePool.Count -lt 16) {
                    $ssp = $rs.SessionStateProxy
                    $ssp.SetVariable('state', $null)
                    $ssp.SetVariable('CliContext', $null)
                    $ssp.SetVariable('NativeContext', $null)
                    $script:ALLPhpFiberRunspacePool.Push($rs)
                    return
                }
            } catch {}
            try { $rs.Dispose() } catch {}
        }
        function Cleanup-PhpFiberWorker($fs, [bool]$rethrowAbnormal = $false) {
            if ($null -eq $fs) { return }
            $abnormalErr = $null
            if ($fs.PSObject.Properties['StackSize'] -and [long]$fs.StackSize -gt 0) {
                if ($null -eq $state -or -not [bool]$state.DestructorsRan) {
                    Free-PhpMemoryAllocation ([long]$fs.StackSize)
                }
                $fs.StackSize = [long]0
            }
            if ($null -ne $fs.PowerShell) {
                try {
                    if ($null -ne $fs.AsyncResult) {
                        [void]$fs.PowerShell.EndInvoke($fs.AsyncResult)
                    }
                } catch {
                    if ($rethrowAbnormal) { $abnormalErr = $_ }
                }
                if ($rethrowAbnormal -and $null -eq $abnormalErr -and $fs.PowerShell.HadErrors -and $fs.PowerShell.Streams.Error.Count -gt 0) {
                    $abnormalErr = $fs.PowerShell.Streams.Error[0]
                }
                try { $fs.PowerShell.Dispose() } catch {}
                $fs.PowerShell = $null
                $fs.AsyncResult = $null
            }
            if ($null -ne $fs.Runspace) {
                if ($null -ne $abnormalErr) { try { $fs.Runspace.Dispose() } catch {} }
                else { Return-PhpFiberRunspace $fs.Runspace }
                $fs.Runspace = $null
            }
            if ($null -ne $fs.Channel) {
                try { $fs.Channel.Dispose() } catch {}
                $fs.Channel = $null
            }
            Update-PhpHasDestructibleTracked
            if ($rethrowAbnormal -and $null -ne $abnormalErr) { throw $abnormalErr }
        }
        function Switch-PhpToFiber($fiberObj, [string]$action, $value, $thrown, $startArgs = $null) {
            $fs = $fiberObj.FiberState
            $callerSnap = Save-PhpExecutionContext $true
            $fs.CallerContext = $callerSnap
            if ($action -ceq 'start') {
                $fs.FiberContext = New-PhpFreshFiberExecutionContext $fiberObj
                $fs.OwnCallStack = @()
            }
            $fiberCallStack = [System.Collections.Generic.List[object]]::new()
            foreach ($cfr in $callerSnap.CallStack) { [void]$fiberCallStack.Add($cfr) }
            $fs.CallerStackBase = $fiberCallStack.Count
            if ($null -ne $fs.OwnCallStack) {
                foreach ($ofr in $fs.OwnCallStack) { [void]$fiberCallStack.Add($ofr) }
            }
            Restore-PhpExecutionContext $fs.FiberContext
            $state.CallStack = $fiberCallStack
            $state.ActiveFiber = $fiberObj
            $ch = $fs.Channel
            $ch.Action = $action
            $ch.Value = $value
            $ch.Thrown = $thrown
            $ch.RawError = $null
            $fs.Running = $true
            $fs.Suspended = $false
            if ($action -ceq 'start') {
                $fs.Started = $true
                $fs.StartArgs = $startArgs
            }
            $sentAction = $action
            $ch.SignalFiber()
            while (-not $ch.WaitForFiberTimeout(50)) {
                if ($null -ne $fs.AsyncResult -and $fs.AsyncResult.IsCompleted) {
                    [void]$ch.WaitForFiberTimeout(10)
                    break
                }
            }
            $fs.CallerContext = $null
            Restore-PhpExecutionContext $callerSnap
            $resAction = [string]$ch.Action
            $resValue = $ch.Value
            $resThrown = $ch.Thrown
            $resRawErr = $ch.RawError
            if ($resAction -ceq 'suspended') {
                if ($fs.PSObject.Properties['IsGcDestructorFiber'] -and [bool]$fs.IsGcDestructorFiber) {
                    $fs.DetachedFromGc = $true
                }
                return $resValue
            }
            $abortedNoSignal = ($resAction -ceq $sentAction)
            Cleanup-PhpFiberWorker $fs $abortedNoSignal
            if ($resAction -ceq 'returned' -or $resAction -ceq 'force_closed') {
                return $null
            }
            if ($resAction -ceq 'threw' -and $null -ne $resThrown) {
                Throw-PhpObject $resThrown
            }
            if ($null -ne $resRawErr) {
                throw $resRawErr
            }
            return $null
        }
        function Close-PhpFiberOnDestruct($fiberObj, [bool]$isShutdown = $false) {
            if ($null -eq $fiberObj -or -not ($fiberObj.PSObject.Properties['FiberState']) -or $null -eq $fiberObj.FiberState) { return }
            $fs = $fiberObj.FiberState
            if ([bool]$fs.Terminated) {
                $fs.Callback = $null
                $fs.FiberContext = $null
                $fs.ReturnValue = $null
                return
            }
            if (-not [bool]$fs.Started) {
                $fs.Terminated = $true
                $fs.Callback = $null
                $fs.FiberContext = $null
                return
            }
            if ([bool]$fs.Running) { return }
            if ([bool]$fs.Suspended) {
                $fs.ForceClosing = $true
                try {
                    [void](Switch-PhpToFiber $fiberObj 'force_close' $null $null)
                } finally {
                    $fs.Callback = $null
                    $fs.FiberContext = $null
                    $fs.OwnCallStack = $null
                }
            }
        }
        function Invoke-PhpGcDestructorsInFiber($dtorTargets) {
            if ($null -eq $dtorTargets -or $dtorTargets.Count -eq 0) { return }
            $box = [pscustomobject]@{ Index = 0; ChainEx = $null }
            $pushedGcBuiltin = $false
            $savedGcBuiltin = $state.ActiveBuiltinFrame
            if ($null -ne $savedGcBuiltin) {
                [void]$state.CallStack.Add($savedGcBuiltin)
                $state.ActiveBuiltinFrame = $null
                $pushedGcBuiltin = $true
            }
            try {
                while ($box.Index -lt $dtorTargets.Count) {
                    Ensure-PhpPrelude
                    $gcFiber = [pscustomobject]@{
                        PhpType = 'object'; Id = (New-PhpObjectId); Class = 'Fiber'
                        Props = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                        PrivateProps = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                        UnsetProps = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                    }
                    $gcFs = [pscustomobject]@{
                        Callback = $null
                        Started = $false
                        Running = $false
                        Suspended = $false
                        Terminated = $false
                        ForceClosing = $false
                        HasReturn = $false
                        ReturnValue = $null
                        Threw = $false
                        BailedOut = $false
                        StartArgs = $null
                        Channel = [AllPhp.FiberRuntime.FiberChannelV2]::new()
                        PowerShell = $null
                        AsyncResult = $null
                        Runspace = (Get-PhpFiberRunspace)
                        FiberContext = $null
                        CallerContext = $null
                        OwnCallStack = @()
                        CallerStackBase = 0
                        StackSize = [long]0
                        IsGcDestructorFiber = $true
                        DetachedFromGc = $false
                    }
                    $gcFiber | Add-Member -NotePropertyName FiberState -NotePropertyValue $gcFs -Force
                    [void]$state.ActiveFibers.Add($gcFiber)
                    [void]$state.LiveObjects.Add($gcFiber)
                    if (-not $state.ParsingInternalPrelude) {
                        [void]$state.TrackedObjects.Add($gcFiber)
                        $state['HasDestructibleTracked'] = $true
                    }
                    $ps = [System.Management.Automation.PowerShell]::Create()
                    $ps.Runspace = $gcFs.Runspace
                    [void]$ps.AddScript({
                        param($fiberObj, $fsObj, $chObj, $targets, $stateBox)
                        try {
                            $chObj.WaitForCaller()
                            $gcFrame = [pscustomobject]@{ Name='gc_destructor_fiber'; Line=[long]0; SourcePath=''; Args=@(); IsInternalCallback=$true }
                            [void]$state.CallStack.Add($gcFrame)
                            try {
                                while ($stateBox.Index -lt $targets.Count) {
                                    $curIdx = $stateBox.Index
                                    $stateBox.Index++
                                    $curTarget = $targets[$curIdx]
                                    try {
                                        $prevGcDtorInt = $state.NextCallbackInternalFrame
                                        $state.NextCallbackInternalFrame = $true
                                        try {
                                            Invoke-PhpSingleDestructor $curTarget $false
                                        } finally {
                                            $state.NextCallbackInternalFrame = $prevGcDtorInt
                                        }
                                    } catch {
                                        if (Test-PhpFiberForceClose $_) { throw }
                                        if ($isCli -and (Test-PhpCliExit $_)) { throw }
                                        if ([bool]$fsObj.ForceClosing -or [bool]$fsObj.DetachedFromGc) { throw }
                                        $exObj = Get-PhpThrown $_
                                        if ($null -eq $exObj) { throw }
                                        Remove-PhpCaughtThrown $_
                                        if ($null -eq $stateBox.ChainEx) {
                                            $stateBox.ChainEx = $exObj
                                        } else {
                                            Link-PhpExceptionPrevious $exObj $stateBox.ChainEx
                                            $stateBox.ChainEx = $exObj
                                        }
                                    }
                                    if ([bool]$fsObj.DetachedFromGc) { break }
                                }
                            } finally {
                                if ($state.CallStack.Count -gt 0 -and [object]::ReferenceEquals($state.CallStack[$state.CallStack.Count - 1], $gcFrame)) {
                                    $state.CallStack.RemoveAt($state.CallStack.Count - 1)
                                }
                            }
                            $fsObj.HasReturn = $false
                            $fsObj.Terminated = $true
                            $fsObj.Running = $false
                            $fsObj.Suspended = $false
                            $fsObj.FiberContext = $null
                            $chObj.Action = 'returned'
                            $chObj.Value = $null
                        } catch {
                            $fsObj.Terminated = $true
                            $fsObj.Running = $false
                            $fsObj.Suspended = $false
                            $fsObj.FiberContext = $null
                            if (Test-PhpFiberForceClose $_) {
                                $fsObj.BailedOut = $true
                                $chObj.Action = 'force_closed'
                            } elseif ($isCli -and (Test-PhpCliExit $_)) {
                                $fsObj.BailedOut = $true
                                $chObj.Action = 'cli_exit'
                                $chObj.RawError = $_
                            } else {
                                $thrownEx = Get-PhpThrown $_
                                if ($null -ne $thrownEx) {
                                    Remove-PhpCaughtThrown $_
                                    $fsObj.Threw = $true
                                    $chObj.Action = 'threw'
                                    $chObj.Thrown = $thrownEx
                                    $chObj.RawError = $_
                                } else {
                                    $fsObj.BailedOut = $true
                                    $chObj.Action = 'host_error'
                                    $chObj.RawError = $_
                                }
                            }
                        } finally {
                            $chObj.SignalCaller()
                        }
                    }).AddArgument($gcFiber).AddArgument($gcFs).AddArgument($gcFs.Channel).AddArgument($dtorTargets).AddArgument($box)
                    $gcFs.PowerShell = $ps
                    $gcFs.AsyncResult = $ps.BeginInvoke()
                    [void](Switch-PhpToFiber $gcFiber 'start' $null $null $null)
                    if ($box.Index -lt $dtorTargets.Count -and [bool]$gcFs.Suspended) {
                        if (-not (Test-PhpObjectStillReferenced $gcFiber)) {
                            Invoke-PhpSingleDestructor $gcFiber $false
                        }
                    }
                }
                if ($null -ne $box.ChainEx) {
                    Throw-PhpObject $box.ChainEx
                }
            } finally {
                if ($pushedGcBuiltin) {
                    if ($state.CallStack.Count -gt 0) { $state.CallStack.RemoveAt($state.CallStack.Count - 1) }
                    $state.ActiveBuiltinFrame = $savedGcBuiltin
                }
            }
        }
        function Dispose-AllPhpFibers {
            if ($null -eq $state -or -not $state.ContainsKey('ActiveFibers') -or $null -eq $state.ActiveFibers) { return }
            foreach ($af in @($state.ActiveFibers)) {
                if ($null -eq $af -or -not ($af.PSObject.Properties['FiberState']) -or $null -eq $af.FiberState) { continue }
                $afs = $af.FiberState
                if ($afs.PSObject.Properties['StackSize'] -and [long]$afs.StackSize -gt 0) {
                    Free-PhpMemoryAllocation ([long]$afs.StackSize)
                    $afs.StackSize = [long]0
                }
                if ($null -ne $afs.Channel) {
                    $afs.Channel.Action = 'force_close'
                    try { $afs.Channel.SignalFiber() } catch {}
                }
                if ($null -ne $afs.PowerShell) {
                    try { $afs.PowerShell.Stop() } catch {}
                    try { $afs.PowerShell.Dispose() } catch {}
                    $afs.PowerShell = $null
                }
                if ($null -ne $afs.Runspace) {
                    try { $afs.Runspace.Dispose() } catch {}
                    $afs.Runspace = $null
                }
                if ($null -ne $afs.Channel) {
                    try { $afs.Channel.Dispose() } catch {}
                    $afs.Channel = $null
                }
                $afs.Callback = $null
                $afs.FiberContext = $null
            }
        }
        function Invoke-PhpWithRandomExceptionBridge([scriptblock]$action) {
            try {
                return (& $action)
            } catch {
                $curEx = $_.Exception
                while ($null -ne $curEx) {
                    if ($curEx -is [AllPhp.RandomRuntime.PhpBrokenEngineException]) {
                        Throw-PhpError 'Random\BrokenRandomEngineError' $curEx.Message
                    }
                    if ($curEx -is [AllPhp.RandomRuntime.PhpRandomValueException]) {
                        Throw-PhpError 'ValueError' $curEx.Message
                    }
                    if ($curEx -is [AllPhp.RandomRuntime.PhpRandomSerializeException]) {
                        Throw-PhpError 'Exception' $curEx.Message
                    }
                    $curEx = $curEx.InnerException
                }
                throw
            }
        }
        function Read-PhpUserRandomRawBytes($engObj) {
            $prevIntCb = [bool]$state.NextCallbackInternalFrame
            $state.NextCallbackInternalFrame = $true
            try {
                $rawRet = Invoke-PhpMethod $engObj 'generate' @()
            } finally {
                $state.NextCallbackInternalFrame = $prevIntCb
            }
            if (Is-PhpRefCell $rawRet) { $rawRet = $rawRet.Value }
            $bytes = (To-PhpBytes $rawRet).ToArray()
            if ($bytes.Length -eq 0) {
                Throw-PhpError 'Random\BrokenRandomEngineError' 'A random engine must return a non-empty string'
            }
            return ,$bytes
        }
        function Read-PhpUserRandomExactBytes($engObj, [int]$needed) {
            [byte[]]$c = Read-PhpUserRandomRawBytes $engObj
            if ($c.Length -ge $needed) { return ,$c }
            $buf = [byte[]]::new($needed)
            [System.Buffer]::BlockCopy($c, 0, $buf, 0, $c.Length)
            $pos = $c.Length
            while ($pos -lt $needed) {
                [byte[]]$more = Read-PhpUserRandomRawBytes $engObj
                $take = [Math]::Min($more.Length, $needed - $pos)
                [System.Buffer]::BlockCopy($more, 0, $buf, $pos, $take)
                $pos += $take
            }
            return ,$buf
        }
        function Invoke-PhpUserRandomU32($engObj) {
            $b = Read-PhpUserRandomExactBytes $engObj 4
            return [AllPhp.RandomRuntime.ByteHelpers]::ReadUInt32LE($b, 0)
        }
        function Invoke-PhpUserRandomU64($engObj) {
            $b = Read-PhpUserRandomExactBytes $engObj 8
            return [AllPhp.RandomRuntime.ByteHelpers]::ReadUInt64LE($b, 0)
        }
        function Invoke-PhpUserRange32($engObj, [uint32]$umax) {
            [uint32]$r = Invoke-PhpUserRandomU32 $engObj
            if ($umax -eq [uint32]::MaxValue) { return $r }
            [uint32]$span = $umax + [uint32]1
            if (($span -band ($span - [uint32]1)) -eq [uint32]0) { return ($r -band $umax) }
            [uint64]$limit = ([uint64]0x100000000 - ([uint64]0x100000000 % [uint64]$span)) - [uint64]1
            $attempts = 0
            while ([uint64]$r -gt $limit) {
                $attempts++
                if ($attempts -gt 50) {
                    Throw-PhpError 'Random\BrokenRandomEngineError' 'Failed to generate an acceptable random number in 50 attempts'
                }
                $r = Invoke-PhpUserRandomU32 $engObj
            }
            return ($r % $span)
        }
        function Invoke-PhpUserRange64($engObj, [uint64]$umax) {
            [uint64]$r = Invoke-PhpUserRandomU64 $engObj
            if ($umax -eq [uint64]::MaxValue) { return $r }
            [uint64]$span = $umax + [uint64]1
            if (($span -band ($span - [uint64]1)) -eq [uint64]0) { return ($r -band $umax) }
            [uint64]$rem = ([uint64]::MaxValue % $span) + [uint64]1
            [uint64]$limit = if ($rem -eq $span) { [uint64]::MaxValue } else { [uint64]::MaxValue - $rem }
            $attempts = 0
            while ($r -gt $limit) {
                $attempts++
                if ($attempts -gt 50) {
                    Throw-PhpError 'Random\BrokenRandomEngineError' 'Failed to generate an acceptable random number in 50 attempts'
                }
                $r = Invoke-PhpUserRandomU64 $engObj
            }
            return ($r % $span)
        }
        function Invoke-PhpUserRangeInt($engObj, [long]$minVal, [long]$maxVal) {
            [uint64]$umax = ([decimal]$maxVal - [decimal]$minVal)
            if ($umax -le [uint64][uint32]::MaxValue) {
                [uint64]$off = [uint64](Invoke-PhpUserRange32 $engObj ([uint32]$umax))
            } else {
                [uint64]$off = Invoke-PhpUserRange64 $engObj $umax
            }
            return [long]([decimal]$minVal + [decimal]$off)
        }
        function Get-PhpNativeRandomEngine($engObj) {
            if ($null -eq $engObj) { return $null }
            if ($engObj.PSObject.Properties['RandomEngineState'] -and $null -ne $engObj.RandomEngineState) {
                return $engObj.RandomEngineState
            }
            if ($engObj.Class -ceq 'Random\Engine\Secure') {
                $sec = [AllPhp.RandomRuntime.PhpSecureEngine]::new()
                $engObj | Add-Member -NotePropertyName RandomEngineState -NotePropertyValue $sec -Force
                return $sec
            }
            return $null
        }
        function ConvertTo-PhpHexStatesArray($hexArr, [bool]$withCountMode, [int]$countVal, [int]$modeVal) {
            $arr = New-PhpArray
            foreach ($h in $hexArr) {
                Set-PhpArrayItem $arr $null (To-PhpBytes ([string]$h)) $true
            }
            if ($withCountMode) {
                Set-PhpArrayItem $arr $null ([long]$countVal) $true
                Set-PhpArrayItem $arr $null ([long]$modeVal) $true
            }
            return $arr
        }
        function Test-PhpBcMathNumber($v) {
            if (Is-PhpRefCell $v) { $v = $v.Value }
            return ((Is-PhpObject $v) -and (Test-PhpNameEqual ([string]$v.Class) 'BcMath\Number'))
        }
        function New-PhpBcMathNumberObject([string]$valText, [long]$scaleVal) {
            Ensure-PhpPrelude
            $obj = [pscustomobject]@{
                PhpType = 'object'; Id = (New-PhpObjectId); Class = 'BcMath\Number'
                Props = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                PrivateProps = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                UnsetProps = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
            }
            $obj.Props['value'] = To-PhpBytes $valText
            $obj.Props['scale'] = [long]$scaleVal
            if (-not $state.ParsingInternalPrelude) { [void]$state.TrackedObjects.Add($obj) }
            return $obj
        }
        function Get-PhpBcMathObjectText($numObj) {
            if ($numObj.Props.ContainsKey('value') -and -not $numObj.UnsetProps.Contains('value')) {
                return (Get-PhpHostText $numObj.Props['value'])
            }
            return '0'
        }
        function Resolve-PhpBcMathText($val) {
            if (Is-PhpRefCell $val) { $val = $val.Value }
            if (Test-PhpBcMathNumber $val) { return (Get-PhpBcMathObjectText $val) }
            if ($val -is [long] -or $val -is [int]) { return ([long]$val).ToString([Globalization.CultureInfo]::InvariantCulture) }
            return (Get-PhpHostText $val)
        }
        function Test-PhpGmpObject($v) {
            if (Is-PhpRefCell $v) { $v = $v.Value }
            return ((Is-PhpObject $v) -and (Test-PhpNameEqual ([string]$v.Class) 'GMP'))
        }
        function New-PhpGmpObject([System.Numerics.BigInteger]$bi) {
            Ensure-PhpPrelude
            $obj = [pscustomobject]@{
                PhpType = 'object'; Id = (New-PhpObjectId); Class = 'GMP'
                Props = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                PrivateProps = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                UnsetProps = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
            }
            $obj | Add-Member -NotePropertyName GmpValue -NotePropertyValue ([AllPhp.GmpRuntime.PhpGmpValue]::new($bi)) -Force
            if (-not $state.ParsingInternalPrelude) { [void]$state.TrackedObjects.Add($obj) }
            return $obj
        }
        function Get-PhpGmpBigInt($gmpObj) {
            if ($null -ne $gmpObj -and $gmpObj.PSObject.Properties['GmpValue'] -and $null -ne $gmpObj.GmpValue) {
                return [System.Numerics.BigInteger]$gmpObj.GmpValue.Value
            }
            return [System.Numerics.BigInteger]::Zero
        }
        function Resolve-PhpGmpOperand($val, [string]$fnName, [int]$argNum, [string]$paramName, [bool]$allowGmp = $true, [int]$strBase = 0) {
            if (Is-PhpRefCell $val) { $val = $val.Value }
            if ((Get-PhpBuiltinCallPolicy).ArgumentStrict) {
                $okStrict = ($allowGmp -and (Test-PhpGmpObject $val)) -or ($val -is [long]) -or ($val -is [int]) -or (Is-PhpStringValue $val)
                if (-not $okStrict) {
                    $reqTStrict = if ($allowGmp) { 'GMP|string|int' } else { 'string|int' }
                    $actTStrict = if ($val -is [bool]) { if ($val) { 'true' } else { 'false' } } else { Get-PhpBuiltinTypeName $val }
                    Throw-PhpError 'TypeError' ($fnName + '(): Argument #' + $argNum + ' ($' + $paramName + ') must be of type ' + $reqTStrict + ', ' + $actTStrict + ' given')
                }
            }
            if ($allowGmp -and (Test-PhpGmpObject $val)) {
                return (Get-PhpGmpBigInt $val)
            }
            if ($val -is [long] -or $val -is [int]) {
                return [System.Numerics.BigInteger]::new([long]$val)
            }
            if ($val -is [bool]) {
                return $(if ($val) { [System.Numerics.BigInteger]::One } else { [System.Numerics.BigInteger]::Zero })
            }
            if ($val -is [double]) {
                if ([double]::IsNaN($val) -or [double]::IsInfinity($val) -or $val -ge 9223372036854775808.0 -or $val -lt -9223372036854775808.0) {
                    $reqT = if ($allowGmp) { 'GMP|string|int' } else { 'string|int' }
                    Throw-PhpError 'TypeError' ($fnName + '(): Argument #' + $argNum + ' ($' + $paramName + ') must be of type ' + $reqT + ', float given')
                }
                if (($isCli -or $PhpDiagnostics) -and -not $state.ParsingInternalPrelude -and [Math]::Truncate($val) -ne $val) {
                    Write-PhpDiagnostic 8192 ('Implicit conversion from float ' + (Format-PhpFloat $val 0) + ' to int loses precision')
                }
                return [System.Numerics.BigInteger]::new([long][Math]::Truncate($val))
            }
            if (Is-PhpStringValue $val) {
                $txt = Get-PhpHostText $val
                [System.Numerics.BigInteger]$parsedBi = [System.Numerics.BigInteger]::Zero
                if (-not [AllPhp.GmpRuntime.PhpGmpOps]::TryParseString($txt, $strBase, [ref]$parsedBi)) {
                    Throw-PhpError 'ValueError' ($fnName + '(): Argument #' + $argNum + ' ($' + $paramName + ') is not an integer string')
                }
                return $parsedBi
            }
            $reqType = if ($allowGmp) { 'GMP|string|int' } else { 'string|int' }
            Throw-PhpError 'TypeError' ($fnName + '(): Argument #' + $argNum + ' ($' + $paramName + ') must be of type ' + $reqType + ', ' + (Get-PhpBuiltinTypeName $val) + ' given')
        }
        function Invoke-PhpGmpUnserializeState($inst, $numItem, $propsItem, [int]$parseBase = 16, [bool]$emitDynamicDeprecation = $true) {
            if ($null -eq $numItem -or -not (Is-PhpStringValue $numItem)) {
                Throw-PhpError 'Exception' 'Could not unserialize number'
            }
            $numTxt = Get-PhpHostText $numItem
            [System.Numerics.BigInteger]$parsedBi = [System.Numerics.BigInteger]::Zero
            if (-not [AllPhp.GmpRuntime.PhpGmpOps]::TryParseString($numTxt, $parseBase, [ref]$parsedBi)) {
                Throw-PhpError 'Exception' 'Could not unserialize number'
            }
            if ($null -ne $propsItem) {
                if (-not (Is-PhpArray $propsItem)) {
                    Throw-PhpError 'Exception' 'Could not unserialize properties'
                }
                foreach ($pk in $propsItem.Items.Keys) {
                    $pKeyStr = Get-PhpKeyHostText $pk
                    if ($emitDynamicDeprecation -and $pKeyStr -cne 'num') {
                        Write-PhpDiagnostic 8192 ('Creation of dynamic property GMP::$' + $pKeyStr + ' is deprecated')
                    }
                    $pv = $propsItem.Items[$pk]
                    $inst.Props[$pKeyStr] = if (Is-PhpRefCell $pv) { $pv } else { $pv }
                }
            }
            $inst | Add-Member -NotePropertyName GmpValue -NotePropertyValue ([AllPhp.GmpRuntime.PhpGmpValue]::new($parsedBi)) -Force
        }
        function Resolve-PhpBcMathRoundingModeInt($modeVal) {
            if (Is-PhpRefCell $modeVal) { $modeVal = $modeVal.Value }
            if ($null -eq $modeVal) { return [AllPhp.BcMathRuntime.PhpBcMathOps]::ROUND_HALF_AWAY_FROM_ZERO }
            if ((Is-PhpObject $modeVal) -and $modeVal.PSObject.Properties['EnumCase']) {
                switch ([string]$modeVal.EnumCase) {
                    'HalfAwayFromZero' { return [AllPhp.BcMathRuntime.PhpBcMathOps]::ROUND_HALF_AWAY_FROM_ZERO }
                    'HalfTowardsZero'  { return [AllPhp.BcMathRuntime.PhpBcMathOps]::ROUND_HALF_TOWARDS_ZERO }
                    'HalfEven'         { return [AllPhp.BcMathRuntime.PhpBcMathOps]::ROUND_HALF_EVEN }
                    'HalfOdd'          { return [AllPhp.BcMathRuntime.PhpBcMathOps]::ROUND_HALF_ODD }
                    'TowardsZero'      { return [AllPhp.BcMathRuntime.PhpBcMathOps]::ROUND_TOWARDS_ZERO }
                    'AwayFromZero'     { return [AllPhp.BcMathRuntime.PhpBcMathOps]::ROUND_AWAY_FROM_ZERO }
                    'NegativeInfinity' { return [AllPhp.BcMathRuntime.PhpBcMathOps]::ROUND_NEGATIVE_INFINITY }
                    'PositiveInfinity' { return [AllPhp.BcMathRuntime.PhpBcMathOps]::ROUND_POSITIVE_INFINITY }
                }
            }
            return [AllPhp.BcMathRuntime.PhpBcMathOps]::ROUND_HALF_AWAY_FROM_ZERO
        }
        function Get-PhpBcMathDefaultScaleInt {
            if ($null -ne $state -and $state.Ini -and $state.Ini.ContainsKey('bcmath.scale')) {
                [long]$sc = 0
                if ([long]::TryParse(([string]$state.Ini['bcmath.scale']).Trim(), [Globalization.NumberStyles]::Integer, [Globalization.CultureInfo]::InvariantCulture, [ref]$sc)) {
                    if ($sc -lt 0) { return 0 }
                    if ($sc -gt 2147483647) { return 2147483647 }
                    return [int]$sc
                }
            }
            return 0
        }
        function Complete-PhpBcMathResult($res, [bool]$returnObject) {
            if ($null -ne $res.ErrorType) {
                Throw-PhpError $res.ErrorType $res.ErrorMessage
            }
            if ($returnObject) {
                return (New-PhpBcMathNumberObject $res.Value ([long]$res.Scale))
            }
            return (To-PhpBytes $res.Value)
        }
        function Convert-PhpXmlOptStr($v) {
            if ($null -eq $v) { return [NullString]::Value }
            return [string](Get-PhpHostText $v)
        }
        function Convert-PhpXmlReqStr($v) {
            if ($null -eq $v) { return '' }
            return [string](Get-PhpHostText $v)
        }
        function Invoke-PhpXmlWriterOp([string]$op, $self, [object[]]$opArgs) {
            if ($null -eq $opArgs) { $opArgs = @() }
            if ($op -ceq 'XMLWriter::openUri') {
                $uriStr = if ($opArgs.Length -ge 1 -and $null -ne $opArgs[0]) { Get-PhpHostText $opArgs[0] } else { '' }
                $fnName = if ($opArgs.Length -ge 2 -and $null -ne $opArgs[1]) { Get-PhpHostText $opArgs[1] } else { 'XMLWriter::openUri' }
                $isToUri = ($fnName -ceq 'XMLWriter::toUri')
                if ([string]::IsNullOrEmpty($uriStr)) {
                    Throw-PhpError 'ValueError' ($fnName + '(): Argument #1 ($uri) must not be empty')
                }
                $xwObj = [AllPhp.XmlWriterRuntime.PhpXmlWriter]::new()
                $xwObj.Open()
                $xwMode = 'uri'; $xwFile = $null; $xwStream = $null
                if ($uriStr -ieq 'php://memory' -or $uriStr -ieq 'php://temp') {
                    $xwMode = 'memory_discard'
                } elseif ($uriStr -ieq 'php://output' -or $uriStr -ieq 'php://stdout') {
                    $xwMode = 'stdout'
                } else {
                    $pathCand = $uriStr
                    if ($pathCand.IndexOf([char]0) -ge 0) {
                        if ($isToUri) { Throw-PhpError 'ValueError' 'XMLWriter::toUri(): Argument #1 ($uri) must resolve to a valid file path' }
                        Write-PhpDiagnostic 2 ($fnName + '(): Unable to resolve file path')
                        return $false
                    }
                    if ($pathCand -cmatch '^file://(.*)$') {
                        $restFile = $Matches[1]
                        if ($restFile -cmatch '^localhost(/.*)$') { $restFile = $Matches[1] }
                        elseif ($restFile -cnotmatch '^/') { $restFile = '' }
                        $restFile = $restFile.TrimStart('/')
                        $pathCand = $restFile
                    }
                    $maxP = if ($script:ALLPhpCachedConstantsV1 -and $script:ALLPhpCachedConstantsV1.ContainsKey('PHP_MAXPATHLEN')) { [int]$script:ALLPhpCachedConstantsV1['PHP_MAXPATHLEN'] } else { 2048 }
                    if ([string]::IsNullOrEmpty($pathCand) -or $pathCand.EndsWith('/') -or $pathCand.EndsWith('\') -or $uriStr.Length -gt $maxP) {
                        if ($isToUri) { Throw-PhpError 'ValueError' 'XMLWriter::toUri(): Argument #1 ($uri) must resolve to a valid file path' }
                        Write-PhpDiagnostic 2 ($fnName + '(): Unable to resolve file path')
                        return $false
                    }
                    $resolved = Resolve-PhpFilesystemPath $pathCand $true
                    $parentDir = [IO.Path]::GetDirectoryName($resolved)
                    if ([string]::IsNullOrEmpty($resolved) -or [IO.Directory]::Exists($resolved) -or (-not [string]::IsNullOrEmpty($parentDir) -and -not [IO.Directory]::Exists($parentDir))) {
                        if ($isToUri) { Throw-PhpError 'ValueError' 'XMLWriter::toUri(): Argument #1 ($uri) must resolve to a valid file path' }
                        Write-PhpDiagnostic 2 ($fnName + '(): Unable to resolve file path')
                        return $false
                    }
                    try {
                        [IO.File]::WriteAllBytes($resolved, [byte[]]@())
                    } catch {
                        if ($isToUri) { Throw-PhpError 'ValueError' 'XMLWriter::toUri(): Argument #1 ($uri) must resolve to a valid file path' }
                        Write-PhpDiagnostic 2 ($fnName + '(): Unable to resolve file path')
                        return $false
                    }
                    $xwFile = $resolved
                    $xwLockRes = Register-PhpOpenResource ([pscustomobject]@{
                        PhpType='object'; Id=[long]0; ResourceId=(New-PhpResourceId); Class='stream'
                        Props=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                        StreamPath=$resolved; IsPhpResource=$true; StreamPos=[long]0; LockedByXml=$true
                    })
                }
                $self | Add-Member -NotePropertyName XmlWriter -NotePropertyValue $xwObj -Force
                $self | Add-Member -NotePropertyName XmlWriterMode -NotePropertyValue $xwMode -Force
                $self | Add-Member -NotePropertyName XmlWriterFile -NotePropertyValue $xwFile -Force
                $self | Add-Member -NotePropertyName XmlWriterStream -NotePropertyValue $xwStream -Force
                return $true
            }
            if ($op -ceq 'XMLWriter::toUri') {
                $uriArg = $opArgs[0]
                $calledCls = if ($state.ContainsKey('CalledClass') -and -not [string]::IsNullOrEmpty([string]$state['CalledClass'])) { [string]$state['CalledClass'] } else { 'XMLWriter' }
                $inst = Invoke-PhpExpr ([pscustomobject]@{ Kind = 'new'; Name = $calledCls; Args = @() })
                [void](Invoke-PhpXmlWriterOp 'XMLWriter::openUri' $inst @($uriArg, (To-PhpBytes 'XMLWriter::toUri'), [long]1))
                return $inst
            }
            if ($op -ceq 'XMLWriter::openMemory') {
                $xwObj = [AllPhp.XmlWriterRuntime.PhpXmlWriter]::new()
                $xwObj.Open()
                $self | Add-Member -NotePropertyName XmlWriter -NotePropertyValue $xwObj -Force
                $self | Add-Member -NotePropertyName XmlWriterMode -NotePropertyValue 'memory' -Force
                $self | Add-Member -NotePropertyName XmlWriterFile -NotePropertyValue $null -Force
                $self | Add-Member -NotePropertyName XmlWriterStream -NotePropertyValue $null -Force
                return $true
            }
            if ($op -ceq 'XMLWriter::toMemory') {
                $calledCls = if ($state.ContainsKey('CalledClass') -and -not [string]::IsNullOrEmpty([string]$state['CalledClass'])) { [string]$state['CalledClass'] } else { 'XMLWriter' }
                $inst = Invoke-PhpExpr ([pscustomobject]@{ Kind = 'new'; Name = $calledCls; Args = @() })
                [void](Invoke-PhpXmlWriterOp 'XMLWriter::openMemory' $inst @())
                return $inst
            }
            if ($op -ceq 'XMLWriter::toStream') {
                $stream = $opArgs[0]; if (Is-PhpRefCell $stream) { $stream = $stream.Value }
                $isValidSt = ($stream -is [pscustomobject]) -and ($stream.PSObject.Properties['IsPhpResource'] -and [bool]$stream.IsPhpResource) -and ($stream.Class -ceq 'stream') -and (-not ($stream.PSObject.Properties['IsClosed'] -and [bool]$stream.IsClosed))
                if (-not $isValidSt) {
                    Throw-PhpError 'TypeError' 'XMLWriter::toStream(): supplied resource is not a valid stream resource'
                }
                $calledCls = if ($state.ContainsKey('CalledClass') -and -not [string]::IsNullOrEmpty([string]$state['CalledClass'])) { [string]$state['CalledClass'] } else { 'XMLWriter' }
                $inst = Invoke-PhpExpr ([pscustomobject]@{ Kind = 'new'; Name = $calledCls; Args = @() })
                $xwObj = [AllPhp.XmlWriterRuntime.PhpXmlWriter]::new()
                $xwObj.Open()
                $inst | Add-Member -NotePropertyName XmlWriter -NotePropertyValue $xwObj -Force
                $inst | Add-Member -NotePropertyName XmlWriterMode -NotePropertyValue 'stream' -Force
                $inst | Add-Member -NotePropertyName XmlWriterFile -NotePropertyValue $null -Force
                $inst | Add-Member -NotePropertyName XmlWriterStream -NotePropertyValue $stream -Force
                return $inst
            }
            if ($op -ceq 'XMLWriter::__destruct') {
                if ($null -ne $self -and $self.PSObject.Properties['XmlWriter'] -and $null -ne $self.XmlWriter) {
                    $mode = [string]$self.XmlWriterMode
                    if ($mode -in @('uri','stream','stdout') -and $self.XmlWriter.HasPendingBytes()) {
                        [void](Invoke-PhpXmlWriterOp 'XMLWriter::flush' $self @($true))
                    }
                }
                return $null
            }
            if ($op -ceq 'XMLWriter::outputMemory') {
                if ($null -eq $self -or -not $self.PSObject.Properties['XmlWriter'] -or $null -eq $self.XmlWriter) { return ([AllPhp.ByteValues.PhpBytes]::Empty) }
                $flush = if ($opArgs.Length -ge 1) { Is-Truthy $opArgs[0] } else { $true }
                if ([string]$self.XmlWriterMode -cne 'memory') { return ([AllPhp.ByteValues.PhpBytes]::Empty) }
                return ([AllPhp.ByteValues.PhpBytes]::FromBytes($self.XmlWriter.FlushBytes($flush)))
            }
            if ($op -ceq 'XMLWriter::flush') {
                if ($null -eq $self -or -not $self.PSObject.Properties['XmlWriter'] -or $null -eq $self.XmlWriter) { return [long]0 }
                $empty = if ($opArgs.Length -ge 1) { Is-Truthy $opArgs[0] } else { $true }
                $mode = [string]$self.XmlWriterMode
                $b = $self.XmlWriter.FlushBytes($empty)
                if ($mode -ceq 'memory') { return ([AllPhp.ByteValues.PhpBytes]::FromBytes($b)) }
                if ($mode -ceq 'memory_discard') { return [long]$b.Length }
                if ($mode -ceq 'stdout') {
                    if ($b.Length -gt 0) { Write-PhpBytesDirect ([AllPhp.ByteValues.PhpBytes]::FromBytes($b)) $false }
                    return [long]$b.Length
                }
                if ($mode -ceq 'uri') {
                    $fPath = [string]$self.XmlWriterFile
                    if ($b.Length -gt 0 -and -not [string]::IsNullOrEmpty($fPath)) {
                        $fs = [IO.FileStream]::new($fPath, [IO.FileMode]::Append, [IO.FileAccess]::Write, [IO.FileShare]::ReadWrite)
                        try { $fs.Write($b, 0, $b.Length) } finally { $fs.Dispose() }
                    }
                    return [long]$b.Length
                }
                if ($mode -ceq 'stream') {
                    $st = $self.XmlWriterStream
                    if ($null -eq $st -or ($st.PSObject.Properties['IsClosed'] -and [bool]$st.IsClosed)) { return [long]-1 }
                    $resId = if ($st.PSObject.Properties['ResourceId']) { [long]$st.ResourceId } else { [long]0 }
                    if ($resId -eq 2) {
                        if ($b.Length -gt 0) { Write-PhpBytesDirect ([AllPhp.ByteValues.PhpBytes]::FromBytes($b)) $false }
                        return [long]$b.Length
                    }
                    if ($resId -eq 3) {
                        if ($b.Length -gt 0) { Write-PhpBytesDirect ([AllPhp.ByteValues.PhpBytes]::FromBytes($b)) $true }
                        return [long]$b.Length
                    }
                    if ($st.PSObject.Properties['StreamKind'] -and $st.StreamKind -ceq 'memory') {
                        $cur = if ($st.PSObject.Properties['StreamDataBytes'] -and $null -ne $st.StreamDataBytes) { [byte[]]$st.StreamDataBytes } else { [byte[]]@() }
                        $pos = if ($st.PSObject.Properties['StreamPos']) { [int]$st.StreamPos } else { 0 }
                        $newLen = [Math]::Max($cur.Length, $pos + $b.Length)
                        $nextBuf = New-Object byte[] $newLen
                        if ($cur.Length -gt 0) { [Array]::Copy($cur, 0, $nextBuf, 0, $cur.Length) }
                        if ($b.Length -gt 0) { [Array]::Copy($b, 0, $nextBuf, $pos, $b.Length) }
                        $st.StreamDataBytes = $nextBuf
                        $st.StreamPos = [long]($pos + $b.Length)
                        return [long]$b.Length
                    }
                    $sPath = if ($st.PSObject.Properties['StreamPath']) { [string]$st.StreamPath } else { '' }
                    if (-not [string]::IsNullOrEmpty($sPath) -and -not ($sPath -cmatch '^data:')) {
                        $curPos = if ($st.PSObject.Properties['StreamPos']) { [long]$st.StreamPos } else { [long]0 }
                        $fs = [IO.File]::Open($sPath, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::Write, [IO.FileShare]::ReadWrite)
                        try {
                            [void]$fs.Seek($curPos, [IO.SeekOrigin]::Begin)
                            if ($b.Length -gt 0) { $fs.Write($b, 0, $b.Length) }
                            $newWPos = $curPos + $b.Length
                            if ($st.PSObject.Properties['StreamPos']) { $st.StreamPos = $newWPos }
                            else { $st | Add-Member -NotePropertyName StreamPos -NotePropertyValue $newWPos -Force }
                        } finally { $fs.Dispose() }
                        return [long]$b.Length
                    }
                    return [long]-1
                }
                return [long]0
            }
            if ($null -eq $self -or -not $self.PSObject.Properties['XmlWriter'] -or $null -eq $self.XmlWriter) { return $false }
            $xw = $self.XmlWriter
            $res = $null
            switch ($op) {
                'XMLWriter::setIndent'       { return [bool]($xw.SetIndent((Is-Truthy $opArgs[0]))) }
                'XMLWriter::setIndentString' { return [bool]($xw.SetIndentString((Convert-PhpXmlReqStr $opArgs[0]))) }
                'XMLWriter::startComment'    { return [bool]($xw.StartComment()) }
                'XMLWriter::endComment'      { return [bool]($xw.EndComment()) }
                'XMLWriter::endAttribute'    { return [bool]($xw.EndAttribute()) }
                'XMLWriter::endElement'      { return [bool]($xw.EndElement([bool]$opArgs[0])) }
                'XMLWriter::endPi'           { return [bool]($xw.EndPi()) }
                'XMLWriter::startCdata'      { return [bool]($xw.StartCdata()) }
                'XMLWriter::endCdata'        { return [bool]($xw.EndCdata()) }
                'XMLWriter::writeCdata'      { return [bool]($xw.WriteCdata((Convert-PhpXmlReqStr $opArgs[0]))) }
                'XMLWriter::text'            { return [bool]($xw.Text((Convert-PhpXmlReqStr $opArgs[0]))) }
                'XMLWriter::writeRaw'        { return [bool]($xw.WriteRaw((Convert-PhpXmlReqStr $opArgs[0]))) }
                'XMLWriter::startDocument'   { return [bool]($xw.StartDocument((Convert-PhpXmlOptStr $opArgs[0]), (Convert-PhpXmlOptStr $opArgs[1]), (Convert-PhpXmlOptStr $opArgs[2]))) }
                'XMLWriter::endDocument'     { return [bool]($xw.EndDocument()) }
                'XMLWriter::writeComment'    { return [bool]($xw.WriteComment((Convert-PhpXmlReqStr $opArgs[0]))) }
                'XMLWriter::startDtd'        { return [bool]($xw.StartDtd((Convert-PhpXmlReqStr $opArgs[0]), (Convert-PhpXmlOptStr $opArgs[1]), (Convert-PhpXmlOptStr $opArgs[2]))) }
                'XMLWriter::endDtd'          { return [bool]($xw.EndDtd()) }
                'XMLWriter::writeDtd'        { return [bool]($xw.WriteDtd((Convert-PhpXmlReqStr $opArgs[0]), (Convert-PhpXmlOptStr $opArgs[1]), (Convert-PhpXmlOptStr $opArgs[2]), (Convert-PhpXmlOptStr $opArgs[3]))) }
                'XMLWriter::startDtdElement' { return [bool]($xw.StartDtdElement((Convert-PhpXmlReqStr $opArgs[0]))) }
                'XMLWriter::endDtdElement'   { return [bool]($xw.EndDtdElement()) }
                'XMLWriter::writeDtdElement' { return [bool]($xw.WriteDtdElement((Convert-PhpXmlReqStr $opArgs[0]), (Convert-PhpXmlReqStr $opArgs[1]))) }
                'XMLWriter::startDtdAttlist' { return [bool]($xw.StartDtdAttlist((Convert-PhpXmlReqStr $opArgs[0]))) }
                'XMLWriter::endDtdAttlist'   { return [bool]($xw.EndDtdAttlist()) }
                'XMLWriter::writeDtdAttlist' { return [bool]($xw.WriteDtdAttlist((Convert-PhpXmlReqStr $opArgs[0]), (Convert-PhpXmlReqStr $opArgs[1]))) }
                'XMLWriter::startDtdEntity'  { return [bool]($xw.StartDtdEntity((Convert-PhpXmlReqStr $opArgs[0]), (Is-Truthy $opArgs[1]))) }
                'XMLWriter::endDtdEntity'    { return [bool]($xw.EndDtdEntity()) }
                'XMLWriter::writeDtdEntity'  { return [bool]($xw.WriteDtdEntity((Convert-PhpXmlReqStr $opArgs[0]), (Convert-PhpXmlReqStr $opArgs[1]), (Is-Truthy $opArgs[2]), (Convert-PhpXmlOptStr $opArgs[3]), (Convert-PhpXmlOptStr $opArgs[4]), (Convert-PhpXmlOptStr $opArgs[5]))) }
                'XMLWriter::startAttribute'  { $fn = if ($opArgs.Length -ge 2 -and $null -ne $opArgs[1]) { Get-PhpHostText $opArgs[1] } else { 'XMLWriter::startAttribute' }; $ano = if ($opArgs.Length -ge 3) { [int]$opArgs[2] } else { 1 }; $res = $xw.StartAttribute($fn, $ano, (Convert-PhpXmlReqStr $opArgs[0])) }
                'XMLWriter::writeAttribute'  { $fn = if ($opArgs.Length -ge 3 -and $null -ne $opArgs[2]) { Get-PhpHostText $opArgs[2] } else { 'XMLWriter::writeAttribute' }; $ano = if ($opArgs.Length -ge 4) { [int]$opArgs[3] } else { 1 }; $res = $xw.WriteAttribute($fn, $ano, (Convert-PhpXmlReqStr $opArgs[0]), (Convert-PhpXmlReqStr $opArgs[1])) }
                'XMLWriter::startAttributeNs'{ $fn = if ($opArgs.Length -ge 4 -and $null -ne $opArgs[3]) { Get-PhpHostText $opArgs[3] } else { 'XMLWriter::startAttributeNs' }; $pno = if ($opArgs.Length -ge 5) { [int]$opArgs[4] } else { 1 }; $res = $xw.StartAttributeNs($fn, $pno, (Convert-PhpXmlOptStr $opArgs[0]), ($pno + 1), (Convert-PhpXmlReqStr $opArgs[1]), (Convert-PhpXmlOptStr $opArgs[2])) }
                'XMLWriter::writeAttributeNs'{ $fn = if ($opArgs.Length -ge 5 -and $null -ne $opArgs[4]) { Get-PhpHostText $opArgs[4] } else { 'XMLWriter::writeAttributeNs' }; $pno = if ($opArgs.Length -ge 6) { [int]$opArgs[5] } else { 1 }; $res = $xw.WriteAttributeNs($fn, $pno, (Convert-PhpXmlOptStr $opArgs[0]), ($pno + 1), (Convert-PhpXmlReqStr $opArgs[1]), (Convert-PhpXmlOptStr $opArgs[2]), (Convert-PhpXmlReqStr $opArgs[3])) }
                'XMLWriter::startElement'    { $fn = if ($opArgs.Length -ge 2 -and $null -ne $opArgs[1]) { Get-PhpHostText $opArgs[1] } else { 'XMLWriter::startElement' }; $res = $xw.StartElement($fn, (Convert-PhpXmlReqStr $opArgs[0])) }
                'XMLWriter::startElementNs'  { $fn = if ($opArgs.Length -ge 4 -and $null -ne $opArgs[3]) { Get-PhpHostText $opArgs[3] } else { 'XMLWriter::startElementNs' }; $res = $xw.StartElementNs($fn, (Convert-PhpXmlOptStr $opArgs[0]), (Convert-PhpXmlReqStr $opArgs[1]), (Convert-PhpXmlOptStr $opArgs[2])) }
                'XMLWriter::writeElement'    { $fn = if ($opArgs.Length -ge 3 -and $null -ne $opArgs[2]) { Get-PhpHostText $opArgs[2] } else { 'XMLWriter::writeElement' }; $res = $xw.WriteElement($fn, (Convert-PhpXmlReqStr $opArgs[0]), (Convert-PhpXmlOptStr $opArgs[1])) }
                'XMLWriter::writeElementNs'  { $fn = if ($opArgs.Length -ge 5 -and $null -ne $opArgs[4]) { Get-PhpHostText $opArgs[4] } else { 'XMLWriter::writeElementNs' }; $res = $xw.WriteElementNs($fn, (Convert-PhpXmlOptStr $opArgs[0]), (Convert-PhpXmlReqStr $opArgs[1]), (Convert-PhpXmlOptStr $opArgs[2]), (Convert-PhpXmlOptStr $opArgs[3])) }
                'XMLWriter::startPi'         { $fn = if ($opArgs.Length -ge 2 -and $null -ne $opArgs[1]) { Get-PhpHostText $opArgs[1] } else { 'XMLWriter::startPi' }; $ano = if ($opArgs.Length -ge 3) { [int]$opArgs[2] } else { 1 }; $res = $xw.StartPi($fn, $ano, (Convert-PhpXmlReqStr $opArgs[0])) }
                'XMLWriter::writePi'         { $fn = if ($opArgs.Length -ge 3 -and $null -ne $opArgs[2]) { Get-PhpHostText $opArgs[2] } else { 'XMLWriter::writePi' }; $ano = if ($opArgs.Length -ge 4) { [int]$opArgs[3] } else { 1 }; $res = $xw.WritePi($fn, $ano, (Convert-PhpXmlReqStr $opArgs[0]), (Convert-PhpXmlReqStr $opArgs[1])) }
            }
            if ($null -ne $res) {
                if ($null -ne $res.ErrorType) { Throw-PhpError $res.ErrorType $res.ErrorMessage }
                return [bool]$res.BoolValue
            }
            return $false
        }
        function Add-PhpLibXmlError([int]$level, [int]$code, [int]$column, [string]$message, [string]$file, [int]$line, [int]$flags = 0, [string]$fnCtx = 'XMLReader::read') {
            if (($flags -band 32) -ne 0 -or ($flags -band 64) -ne 0 -and $level -eq 1) { return }
            $useInternal = ($state.ContainsKey('LibXmlUseInternalErrors') -and [bool]$state['LibXmlUseInternalErrors'])
            if ($useInternal) {
                if (-not $state.ContainsKey('LibXmlErrors') -or $null -eq $state['LibXmlErrors']) {
                    $state['LibXmlErrors'] = [System.Collections.Generic.List[object]]::new()
                }
                $errObj = [pscustomobject]@{
                    PhpType = 'object'; Id = (New-PhpObjectId); Class = 'LibXMLError'
                    Props = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                    PrivateProps = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                }
                $errObj.Props['level'] = [long]$level
                $errObj.Props['code'] = [long]$code
                $errObj.Props['column'] = [long]$column
                $errObj.Props['message'] = To-PhpBytes ($message + "`n")
                $errObj.Props['file'] = To-PhpBytes $file
                $errObj.Props['line'] = [long]$line
                if (-not $state.ParsingInternalPrelude) { [void]$state.TrackedObjects.Add($errObj) }
                [void]$state['LibXmlErrors'].Add($errObj)
            } else {
                Write-PhpDiagnostic 2 ($fnCtx + '(): ' + $message)
            }
        }
        function Read-PhpStreamAllBytesForXml($stream) {
            if ($null -eq $stream -or -not ($stream -is [pscustomobject]) -or -not ($stream.PSObject.Properties['IsPhpResource'] -and [bool]$stream.IsPhpResource) -or ($stream.Class -cne 'stream') -or ($stream.PSObject.Properties['IsClosed'] -and [bool]$stream.IsClosed)) {
                return $null
            }
            $resId = if ($stream.PSObject.Properties['ResourceId']) { [long]$stream.ResourceId } else { [long]0 }
            if ($resId -eq 1) {
                $inArr = $state['StdinBytes']
                $curPos = [int]$state['StdinPos']
                if ($null -eq $inArr -or $curPos -ge $inArr.Length) { return [byte[]]@() }
                $take = $inArr.Length - $curPos
                $buf = [byte[]]::new($take)
                [Array]::Copy($inArr, $curPos, $buf, 0, $take)
                $state['StdinPos'] = [long]$inArr.Length
                return ,$buf
            }
            if ($stream.PSObject.Properties['StreamKind'] -and $stream.StreamKind -eq 'user' -and $stream.PSObject.Properties['WrapperObject'] -and $null -ne $stream.WrapperObject) {
                $wObj = $stream.WrapperObject
                $ms = [System.IO.MemoryStream]::new()
                try {
                    for ($iter = 0; $iter -lt 65536; $iter++) {
                        $chunk = Invoke-PhpMethod $wObj 'stream_read' @([long]8192)
                        if ($null -eq $chunk -or $chunk -is [bool]) { break }
                        $cb = (To-PhpBytes $chunk).ToArray()
                        if ($cb.Length -eq 0) { break }
                        $ms.Write($cb, 0, $cb.Length)
                    }
                    return ,($ms.ToArray())
                } finally {
                    $ms.Dispose()
                }
            }
            $sPath = if ($stream.PSObject.Properties['StreamPath']) { [string]$stream.StreamPath } else { '' }
            $rawSB = [byte[]]@()
            if ($stream.PSObject.Properties['StreamDataBytes'] -and $null -ne $stream.StreamDataBytes) {
                $rawSB = [byte[]]$stream.StreamDataBytes
            } elseif ($sPath -cmatch '^data:([^,]*),(.*)$') {
                $dMeta = $Matches[1]; $dBody = $Matches[2]
                $rawSB = if ($dMeta -match ';base64') { [Convert]::FromBase64String($dBody) } else { [Text.Encoding]::UTF8.GetBytes([Uri]::UnescapeDataString($dBody)) }
            } elseif (-not [string]::IsNullOrEmpty($sPath) -and [IO.File]::Exists($sPath)) {
                $rawSB = [IO.File]::ReadAllBytes($sPath)
            }
            $curPos = if ($stream.PSObject.Properties['StreamPos']) { [long]$stream.StreamPos } else { [long]0 }
            if ($curPos -ge $rawSB.Length) { return [byte[]]@() }
            $avail = [int]([long]$rawSB.Length - $curPos)
            $outB = [byte[]]::new($avail)
            [Array]::Copy($rawSB, [int]$curPos, $outB, 0, $avail)
            if ($stream.PSObject.Properties['StreamPos']) { $stream.StreamPos = [long]$rawSB.Length }
            else { $stream | Add-Member -NotePropertyName StreamPos -NotePropertyValue ([long]$rawSB.Length) -Force }
            return ,$outB
        }
        function Invoke-PhpXmlReaderOp([string]$op, $self, [object[]]$opArgs) {
            if ($null -eq $opArgs) { $opArgs = @() }
            $getOrCreateXr = {
                param($targetObj)
                if ($null -ne $targetObj -and $targetObj.PSObject.Properties['XmlReader'] -and $null -ne $targetObj.XmlReader) {
                    return $targetObj.XmlReader
                }
                $newXr = [AllPhp.XmlReaderRuntime.PhpXmlReader]::new()
                if ($null -ne $targetObj) {
                    $targetObj | Add-Member -NotePropertyName XmlReader -NotePropertyValue $newXr -Force
                }
                return $newXr
            }
            $resolveSourcePath = {
                param([string]$uriText, [string]$fnName)
                if ($uriText.IndexOf([char]0) -ge 0) {
                    return [pscustomobject]@{ Ok = $false; Mode = 'bad_null'; Path = '' }
                }
                if ($uriText -cmatch '^(data):([^,]*),(.*)$') {
                    $dMeta = $Matches[2]; $dBody = $Matches[3]
                    $raw = if ($dMeta -match ';base64') { [Convert]::FromBase64String($dBody) } else { [Text.Encoding]::UTF8.GetBytes([Uri]::UnescapeDataString($dBody)) }
                    return [pscustomobject]@{ Ok = $true; Mode = 'bytes'; Bytes = $raw; Uri = $uriText }
                }
                $pathCand = $uriText
                if ($pathCand -cmatch '^file://(.*)$') {
                    $restFile = $Matches[1]
                    if ($restFile -cmatch '^localhost(/.*)$') { $restFile = $Matches[1] }
                    $pathCand = $restFile.TrimStart('/')
                }
                $resolved = Resolve-PhpFilesystemPath $pathCand $false
                if ([string]::IsNullOrEmpty($resolved) -or [IO.Directory]::Exists($resolved) -or -not [IO.File]::Exists($resolved)) {
                    return [pscustomobject]@{ Ok = $false; Mode = 'not_found'; Path = $resolved }
                }
                return [pscustomobject]@{ Ok = $true; Mode = 'file'; Path = $resolved; Uri = $uriText }
            }
            if ($op -in @('XMLReader::open','XMLReader::fromUri','XMLReader::XML','XMLReader::fromString','XMLReader::fromStream')) {
                $isStaticFactory = $op -in @('XMLReader::fromUri','XMLReader::fromString','XMLReader::fromStream')
                $recvObj = if (-not $isStaticFactory -and $state.ContainsKey('StaticCallReceiver')) { $state['StaticCallReceiver'] } else { $null }
                $isInstCall = ($null -ne $recvObj -and (Is-PhpObject $recvObj) -and (Test-PhpInstanceOf $recvObj.Class 'XMLReader'))
                $fnDisp = $op
                if ($op -in @('XMLReader::open','XMLReader::fromUri')) {
                    $uriStr = if ($opArgs.Length -ge 1 -and $null -ne $opArgs[0]) { Get-PhpHostText $opArgs[0] } else { '' }
                    $encStr = if ($opArgs.Length -ge 2 -and $null -ne $opArgs[1]) { Get-PhpHostText $opArgs[1] } else { $null }
                    $flags = if ($opArgs.Length -ge 3 -and $null -ne $opArgs[2]) { [int]$opArgs[2] } else { 0 }
                    if ([string]::IsNullOrEmpty($uriStr)) {
                        Throw-PhpError 'ValueError' ($fnDisp + '(): Argument #1 ($uri) must not be empty')
                    }
                    if ($null -ne $encStr -and $encStr.IndexOf([char]0) -ge 0) {
                        Throw-PhpError 'ValueError' ($fnDisp + '(): Argument #2 ($encoding) must not contain any null bytes')
                    }
                    if ($null -ne $encStr -and -not [AllPhp.XmlReaderRuntime.PhpXmlReader]::IsValidEncodingName($encStr)) {
                        Throw-PhpError 'ValueError' ($fnDisp + '(): Argument #2 ($encoding) must be a valid character encoding')
                    }
                    $srcRes = & $resolveSourcePath $uriStr $fnDisp
                    if (-not $srcRes.Ok) {
                        if ($op -ceq 'XMLReader::fromUri') { Throw-PhpError 'Error' 'Unable to open source data' }
                        Write-PhpDiagnostic 2 ($fnDisp + '(): Unable to open source data')
                        return $false
                    }
                    $targetInst = if ($isInstCall) {
                        $recvObj
                    } else {
                        $calledCls = if ($state.ContainsKey('CalledClass') -and -not [string]::IsNullOrEmpty([string]$state['CalledClass'])) { [string]$state['CalledClass'] } else { 'XMLReader' }
                        Invoke-PhpExpr ([pscustomobject]@{ Kind = 'new'; Name = $calledCls; Args = @() })
                    }
                    $xr = & $getOrCreateXr $targetInst
                    $opened = if ($srcRes.Mode -ceq 'bytes') { $xr.OpenBytesWithUri($srcRes.Bytes, $srcRes.Uri, $encStr, $flags) } else { $xr.OpenFile($srcRes.Path, $srcRes.Uri, $encStr, $flags) }
                    if (-not $opened) {
                        if ($op -ceq 'XMLReader::fromUri') { Throw-PhpError 'Error' 'Unable to open source data' }
                        Write-PhpDiagnostic 2 ($fnDisp + '(): Unable to open source data')
                        return $false
                    }
                    if ($srcRes.Mode -ceq 'file') {
                        [void](Register-PhpOpenResource ([pscustomobject]@{
                            PhpType='object'; Id=[long]0; ResourceId=(New-PhpResourceId); Class='stream'
                            Props=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                            StreamPath=$srcRes.Path; IsPhpResource=$true; StreamPos=[long]0; LockedByXml=$true
                        }))
                    }
                    $targetInst | Add-Member -NotePropertyName XmlReaderFlags -NotePropertyValue $flags -Force
                    if ($isInstCall) { return $true }
                    return $targetInst
                }
                if ($op -in @('XMLReader::XML','XMLReader::fromString')) {
                    $srcBytes = if ($opArgs.Length -ge 1 -and $null -ne $opArgs[0]) { (To-PhpBytes $opArgs[0]).ToArray() } else { [byte[]]@() }
                    $encStr = if ($opArgs.Length -ge 2 -and $null -ne $opArgs[1]) { Get-PhpHostText $opArgs[1] } else { $null }
                    $flags = if ($opArgs.Length -ge 3 -and $null -ne $opArgs[2]) { [int]$opArgs[2] } else { 0 }
                    if ($srcBytes.Length -eq 0) {
                        Throw-PhpError 'ValueError' ($fnDisp + '(): Argument #1 ($source) must not be empty')
                    }
                    if ($null -ne $encStr -and $encStr.IndexOf([char]0) -ge 0) {
                        Throw-PhpError 'ValueError' ($fnDisp + '(): Argument #2 ($encoding) must not contain any null bytes')
                    }
                    if ($null -ne $encStr -and -not [AllPhp.XmlReaderRuntime.PhpXmlReader]::IsValidEncodingName($encStr)) {
                        Throw-PhpError 'ValueError' ($fnDisp + '(): Argument #2 ($encoding) must be a valid character encoding')
                    }
                    $targetInst = if ($isInstCall) {
                        $recvObj
                    } else {
                        $calledCls = if ($state.ContainsKey('CalledClass') -and -not [string]::IsNullOrEmpty([string]$state['CalledClass'])) { [string]$state['CalledClass'] } else { 'XMLReader' }
                        Invoke-PhpExpr ([pscustomobject]@{ Kind = 'new'; Name = $calledCls; Args = @() })
                    }
                    $xr = & $getOrCreateXr $targetInst
                    $defBase = 'file:/' + (Get-PhpCwd).Replace('\','/').TrimEnd('/') + '/'
                    [void]$xr.OpenString($srcBytes, $encStr, $flags, $defBase)
                    $targetInst | Add-Member -NotePropertyName XmlReaderFlags -NotePropertyValue $flags -Force
                    if ($isInstCall) { return $true }
                    return $targetInst
                }
                if ($op -ceq 'XMLReader::fromStream') {
                    $stream = if ($opArgs.Length -ge 1) { $opArgs[0] } else { $null }
                    if (Is-PhpRefCell $stream) { $stream = $stream.Value }
                    $encStr = if ($opArgs.Length -ge 2 -and $null -ne $opArgs[1]) { Get-PhpHostText $opArgs[1] } else { $null }
                    $flags = if ($opArgs.Length -ge 3 -and $null -ne $opArgs[2]) { [int]$opArgs[2] } else { 0 }
                    $docUri = if ($opArgs.Length -ge 4 -and $null -ne $opArgs[3]) { Get-PhpHostText $opArgs[3] } else { '' }
                    if ($null -eq $stream -or -not ($stream -is [pscustomobject]) -or -not ($stream.PSObject.Properties['IsPhpResource'] -and [bool]$stream.IsPhpResource)) {
                        Throw-PhpError 'TypeError' ('XMLReader::fromStream(): Argument #1 ($stream) must be of type resource, ' + (Get-PhpBuiltinTypeName $stream) + ' given')
                    }
                    if ($stream.Class -cne 'stream' -or ($stream.PSObject.Properties['IsClosed'] -and [bool]$stream.IsClosed)) {
                        Throw-PhpError 'TypeError' 'XMLReader::fromStream(): supplied resource is not a valid stream resource'
                    }
                    if ($null -ne $encStr -and $encStr.IndexOf([char]0) -ge 0) {
                        Throw-PhpError 'ValueError' 'XMLReader::fromStream(): Argument #2 ($encoding) must not contain any null bytes'
                    }
                    if ($null -ne $encStr -and -not [AllPhp.XmlReaderRuntime.PhpXmlReader]::IsValidEncodingName($encStr)) {
                        Throw-PhpError 'ValueError' 'XMLReader::fromStream(): Argument #2 ($encoding) must be a valid character encoding'
                    }
                    $stBytes = Read-PhpStreamAllBytesForXml $stream
                    if ($null -eq $stBytes) {
                        Throw-PhpError 'TypeError' 'XMLReader::fromStream(): supplied resource is not a valid stream resource'
                    }
                    $calledCls = if ($state.ContainsKey('CalledClass') -and -not [string]::IsNullOrEmpty([string]$state['CalledClass'])) { [string]$state['CalledClass'] } else { 'XMLReader' }
                    $targetInst = Invoke-PhpExpr ([pscustomobject]@{ Kind = 'new'; Name = $calledCls; Args = @() })
                    $xr = & $getOrCreateXr $targetInst
                    [void]$xr.OpenBytesWithUri($stBytes, $docUri, $encStr, $flags)
                    $targetInst | Add-Member -NotePropertyName XmlReaderFlags -NotePropertyValue $flags -Force
                    return $targetInst
                }
            }
            $xr = & $getOrCreateXr $self
            $flagsVal = if ($null -ne $self -and $self.PSObject.Properties['XmlReaderFlags']) { [int]$self.XmlReaderFlags } else { 0 }
            switch ($op) {
                { $_ -in @('XMLReader::getProp','XMLReader::getPropRaw') } {
                    $pName = if ($opArgs.Length -ge 1 -and $null -ne $opArgs[0]) { Get-PhpHostText $opArgs[0] } else { '' }
                    switch ($pName) {
                        'attributeCount' { return [long]$xr.GetAttributeCount() }
                        'baseURI'        { return (To-PhpBytes $xr.GetBaseUri()) }
                        'depth'          { return [long]$xr.GetDepth() }
                        'hasAttributes'  { return [bool]$xr.GetHasAttributes() }
                        'hasValue'       { return [bool]$xr.GetHasValue() }
                        'isDefault'      { return [bool]$xr.GetIsDefault() }
                        'isEmptyElement' {
                            if (-not $xr.IsPositioned()) {
                                if ($op -ceq 'XMLReader::getPropRaw') {
                                    $state['PendingXmlReaderVarDumpError'] = $true
                                    return [pscustomobject]@{ XmlReaderUnsetProp = $true }
                                }
                                Throw-PhpError 'Error' 'Failed to read property because no XML data has been read yet'
                            }
                            return [bool]$xr.GetIsEmptyElement()
                        }
                        'localName'      { return (To-PhpBytes $xr.GetLocalName()) }
                        'name'           { return (To-PhpBytes $xr.GetName()) }
                        'namespaceURI'   { return (To-PhpBytes $xr.GetNamespaceUri()) }
                        'nodeType'       { return [long]$xr.GetNodeType() }
                        'prefix'         { return (To-PhpBytes $xr.GetPrefix()) }
                        'value'          { return (To-PhpBytes $xr.GetValue()) }
                        'xmlLang'        { return (To-PhpBytes $xr.GetXmlLang()) }
                        default          { return $null }
                    }
                }
                'XMLReader::close' {
                    $xr.Close()
                    return $true
                }
                'XMLReader::read' {
                    if (-not $xr.HasSource()) {
                        Throw-PhpError 'Error' 'Data must be loaded before reading'
                    }
                    $xErr = $null
                    $ok = $xr.Read([ref]$xErr)
                    if ($null -ne $xErr) {
                        Add-PhpLibXmlError $xErr.Level $xErr.Code $xErr.Column $xErr.Message $xErr.File $xErr.Line $flagsVal 'XMLReader::read'
                    }
                    return [bool]$ok
                }
                'XMLReader::next' {
                    if (-not $xr.HasSource()) {
                        Throw-PhpError 'Error' 'Data must be loaded before reading'
                    }
                    $ln = if ($opArgs.Length -ge 1 -and $null -ne $opArgs[0]) { Get-PhpHostText $opArgs[0] } else { $null }
                    $xErr = $null
                    $ok = $xr.Next($ln, [ref]$xErr)
                    if ($null -ne $xErr) {
                        Add-PhpLibXmlError $xErr.Level $xErr.Code $xErr.Column $xErr.Message $xErr.File $xErr.Line $flagsVal 'XMLReader::next'
                    }
                    return [bool]$ok
                }
                'XMLReader::getAttribute' {
                    $an = if ($opArgs.Length -ge 1 -and $null -ne $opArgs[0]) { Get-PhpHostText $opArgs[0] } else { '' }
                    if ($an.Length -eq 0) { Throw-PhpError 'ValueError' 'XMLReader::getAttribute(): Argument #1 ($name) must not be empty' }
                    $v = $xr.GetAttribute($an)
                    if ($null -eq $v) { return $null }
                    $vb = To-PhpBytes $v
                    if ($state.MemoryLimitBytes -ge 0 -and $vb.Length -gt 65536) { Add-PhpMemoryAllocation ([long]$vb.Length) }
                    return $vb
                }
                'XMLReader::getAttributeNo' {
                    $idx = if ($opArgs.Length -ge 1 -and $null -ne $opArgs[0]) { [long]$opArgs[0] } else { [long]0 }
                    if ($idx -lt 0 -or $idx -gt 2147483647) { return $null }
                    $v = $xr.GetAttributeNo([int]$idx)
                    if ($null -eq $v) { return $null }
                    $vb = To-PhpBytes $v
                    if ($state.MemoryLimitBytes -ge 0 -and $vb.Length -gt 65536) { Add-PhpMemoryAllocation ([long]$vb.Length) }
                    return $vb
                }
                'XMLReader::getAttributeNs' {
                    $an = if ($opArgs.Length -ge 1 -and $null -ne $opArgs[0]) { Get-PhpHostText $opArgs[0] } else { '' }
                    if ($opArgs.Length -lt 2 -or $null -eq $opArgs[1]) {
                        Write-PhpDiagnostic 8192 'XMLReader::getAttributeNs(): Passing null to parameter #2 ($namespace) of type string is deprecated'
                        $ns = ''
                    } else {
                        $ns = Get-PhpHostText $opArgs[1]
                    }
                    if ($an.Length -eq 0) { Throw-PhpError 'ValueError' 'XMLReader::getAttributeNs(): Argument #1 ($name) must not be empty' }
                    if ($ns.Length -eq 0) { Throw-PhpError 'ValueError' 'XMLReader::getAttributeNs(): Argument #2 ($namespace) must not be empty' }
                    $v = $xr.GetAttributeNs($an, $ns)
                    if ($null -eq $v) { return $null }
                    $vb = To-PhpBytes $v
                    if ($state.MemoryLimitBytes -ge 0 -and $vb.Length -gt 65536) { Add-PhpMemoryAllocation ([long]$vb.Length) }
                    return $vb
                }
                'XMLReader::moveToAttribute' {
                    $an = if ($opArgs.Length -ge 1 -and $null -ne $opArgs[0]) { Get-PhpHostText $opArgs[0] } else { '' }
                    if ($an.Length -eq 0) { Throw-PhpError 'ValueError' 'XMLReader::moveToAttribute(): Argument #1 ($name) must not be empty' }
                    return [bool]$xr.MoveToAttribute($an)
                }
                'XMLReader::moveToAttributeNo' {
                    $idx = if ($opArgs.Length -ge 1 -and $null -ne $opArgs[0]) { [long]$opArgs[0] } else { [long]0 }
                    if ($idx -lt 0 -or $idx -gt 2147483647) { return [bool]$xr.MoveToAttributeNo(-1) }
                    return [bool]$xr.MoveToAttributeNo([int]$idx)
                }
                'XMLReader::moveToAttributeNs' {
                    $an = if ($opArgs.Length -ge 1 -and $null -ne $opArgs[0]) { Get-PhpHostText $opArgs[0] } else { '' }
                    if ($opArgs.Length -lt 2 -or $null -eq $opArgs[1]) {
                        Write-PhpDiagnostic 8192 'XMLReader::moveToAttributeNs(): Passing null to parameter #2 ($namespace) of type string is deprecated'
                        $ns = ''
                    } else {
                        $ns = Get-PhpHostText $opArgs[1]
                    }
                    if ($an.Length -eq 0) { Throw-PhpError 'ValueError' 'XMLReader::moveToAttributeNs(): Argument #1 ($name) must not be empty' }
                    if ($ns.Length -eq 0) { Throw-PhpError 'ValueError' 'XMLReader::moveToAttributeNs(): Argument #2 ($namespace) must not be empty' }
                    return [bool]$xr.MoveToAttributeNs($an, $ns)
                }
                'XMLReader::moveToElement'        { return [bool]$xr.MoveToElement() }
                'XMLReader::moveToFirstAttribute' { return [bool]$xr.MoveToFirstAttribute() }
                'XMLReader::moveToNextAttribute'  { return [bool]$xr.MoveToNextAttribute() }
                'XMLReader::lookupNamespace' {
                    $px = if ($opArgs.Length -ge 1 -and $null -ne $opArgs[0]) { Get-PhpHostText $opArgs[0] } else { '' }
                    $v = $xr.LookupNamespace($px)
                    if ($null -eq $v) { return $null }
                    $vb = To-PhpBytes $v
                    if ($state.MemoryLimitBytes -ge 0 -and $vb.Length -gt 65536) { Add-PhpMemoryAllocation ([long]$vb.Length) }
                    return $vb
                }
                'XMLReader::readInnerXml' {
                    $vb = To-PhpBytes $xr.ReadInnerXml()
                    if ($state.MemoryLimitBytes -ge 0 -and $vb.Length -gt 65536) { Add-PhpMemoryAllocation ([long]$vb.Length) }
                    return $vb
                }
                'XMLReader::readOuterXml' {
                    $vb = To-PhpBytes $xr.ReadOuterXml()
                    if ($state.MemoryLimitBytes -ge 0 -and $vb.Length -gt 65536) { Add-PhpMemoryAllocation ([long]$vb.Length) }
                    return $vb
                }
                'XMLReader::readString' {
                    $vb = To-PhpBytes $xr.ReadString()
                    if ($state.MemoryLimitBytes -ge 0 -and $vb.Length -gt 65536) { Add-PhpMemoryAllocation ([long]$vb.Length) }
                    return $vb
                }
                'XMLReader::getParserProperty' {
                    if (-not $xr.HasSource()) { Throw-PhpError 'Error' 'Cannot access parser properties before loading data' }
                    $pr = if ($opArgs.Length -ge 1 -and $null -ne $opArgs[0]) { [long]$opArgs[0] } else { [long]0 }
                    $isVal = $false
                    $resPr = if ($pr -ge 1 -and $pr -le 4) { $xr.GetParserProperty([int]$pr, [ref]$isVal) } else { $false }
                    if (-not $isVal) {
                        Throw-PhpError 'ValueError' 'XMLReader::getParserProperty(): Argument #1 ($property) must be a valid parser property'
                    }
                    return [bool]$resPr
                }
                'XMLReader::setParserProperty' {
                    if (-not $xr.HasSource()) { Throw-PhpError 'Error' 'Cannot access parser properties before loading data' }
                    $pr = if ($opArgs.Length -ge 1 -and $null -ne $opArgs[0]) { [long]$opArgs[0] } else { [long]0 }
                    $pv = if ($opArgs.Length -ge 2 -and $null -ne $opArgs[1]) { [bool]$opArgs[1] } else { $false }
                    if ($pr -lt 1 -or $pr -gt 4 -or -not $xr.SetParserProperty([int]$pr, $pv)) {
                        Throw-PhpError 'ValueError' 'XMLReader::setParserProperty(): Argument #1 ($property) must be a valid parser property'
                    }
                    return $true
                }
                'XMLReader::setSchema' {
                    $hasFn = ($opArgs.Length -ge 1 -and $null -ne $opArgs[0])
                    $fn = if ($hasFn) { Get-PhpHostText $opArgs[0] } else { $null }
                    if ($hasFn -and $fn.Length -eq 0) { Throw-PhpError 'ValueError' 'XMLReader::setSchema(): Argument #1 ($filename) must not be empty' }
                    if (-not $xr.HasSource()) { Throw-PhpError 'Error' 'Schema must be set prior to reading' }
                    $resolvedSc = if ($null -ne $fn) { Resolve-PhpFilesystemPath $fn $false } else { $null }
                    $scErr = $null
                    $okSc = $xr.SetSchemaFile($resolvedSc, [ref]$scErr)
                    if (-not $okSc -and $null -ne $scErr) {
                        Write-PhpDiagnostic 2 ('XMLReader::setSchema(): ' + $scErr)
                    }
                    return [bool]$okSc
                }
                'XMLReader::setRelaxNGSchema' {
                    $hasFn = ($opArgs.Length -ge 1 -and $null -ne $opArgs[0])
                    $fn = if ($hasFn) { Get-PhpHostText $opArgs[0] } else { $null }
                    if ($hasFn -and $fn.Length -eq 0) { Throw-PhpError 'ValueError' 'XMLReader::setRelaxNGSchema(): Argument #1 ($filename) must not be empty' }
                    $resolvedRng = if ($null -ne $fn) { Resolve-PhpFilesystemPath $fn $false } else { $null }
                    $rErr = $null
                    $okR = $xr.SetRelaxNGSource($null, $resolvedRng, [ref]$rErr)
                    if (-not $okR -and $null -ne $rErr) { Write-PhpDiagnostic 2 ('XMLReader::setRelaxNGSchema(): ' + $rErr) }
                    return [bool]$okR
                }
                'XMLReader::setRelaxNGSchemaSource' {
                    $src = if ($opArgs.Length -ge 1 -and $null -ne $opArgs[0]) { Get-PhpHostText $opArgs[0] } else { $null }
                    $rErr = $null
                    $okR = $xr.SetRelaxNGSource($src, $null, [ref]$rErr)
                    if (-not $okR -and $null -ne $rErr) { Write-PhpDiagnostic 2 ('XMLReader::setRelaxNGSchemaSource(): ' + $rErr) }
                    return [bool]$okR
                }
                'XMLReader::isValid' {
                    return [bool]$xr.IsValid()
                }
                'XMLReader::expand' {
                    return $false
                }
                'XMLReader::__clone' {
                    Throw-PhpError 'Error' 'Trying to clone an uncloneable object of class XMLReader'
                }
            }
            return $false
        }
        function Get-PhpZipArchiveState($obj) {
            if ($null -ne $obj -and $obj.PSObject.Properties['ZipArchiveState'] -and $null -ne $obj.ZipArchiveState) {
                return $obj.ZipArchiveState
            }
            $za = [AllPhp.ZipRuntime.PhpZipArchive]::new()
            if ($null -ne $obj) {
                $obj | Add-Member -NotePropertyName ZipArchiveState -NotePropertyValue $za -Force
            }
            return $za
        }
        function ConvertTo-PhpZipStatArray($st) {
            $arr = New-PhpArray
            Set-PhpArrayItem $arr 'name' (To-PhpBytes ([string]$st.Name)) $false
            Set-PhpArrayItem $arr 'index' ([long]$st.Index) $false
            Set-PhpArrayItem $arr 'crc' ([long]$st.Crc) $false
            Set-PhpArrayItem $arr 'size' ([long]$st.Size) $false
            Set-PhpArrayItem $arr 'mtime' ([long]$st.Mtime) $false
            Set-PhpArrayItem $arr 'comp_size' ([long]$st.CompSize) $false
            Set-PhpArrayItem $arr 'comp_method' ([long]$st.CompMethod) $false
            Set-PhpArrayItem $arr 'encryption_method' ([long]$st.EncryptionMethod) $false
            return $arr
        }
        function Expand-PhpZipBraces([string]$pat) {
            $lIdx = $pat.IndexOf('{')
            if ($lIdx -lt 0) { return @($pat) }
            $depth = 0; $rIdx = -1; $parts = [System.Collections.Generic.List[string]]::new(); $start = $lIdx + 1
            for ($i = $lIdx; $i -lt $pat.Length; $i++) {
                $ch = $pat[$i]
                if ($ch -eq '{') { $depth++ }
                elseif ($ch -eq '}') {
                    $depth--
                    if ($depth -eq 0) {
                        [void]$parts.Add($pat.Substring($start, $i - $start))
                        $rIdx = $i
                        break
                    }
                } elseif ($ch -eq ',' -and $depth -eq 1) {
                    [void]$parts.Add($pat.Substring($start, $i - $start))
                    $start = $i + 1
                }
            }
            if ($rIdx -lt 0) { return @($pat) }
            $prefix = $pat.Substring(0, $lIdx)
            $suffix = $pat.Substring($rIdx + 1)
            $res = [System.Collections.Generic.List[string]]::new()
            foreach ($p in $parts) {
                foreach ($exp in (Expand-PhpZipBraces ($prefix + $p + $suffix))) {
                    [void]$res.Add($exp)
                }
            }
            return $res.ToArray()
        }
        function Resolve-PhpZipGlobFiles([string]$pattern, [int]$globFlags) {
            $useBrace = (($globFlags -band 1024) -ne 0) -or ($pattern.IndexOf('{') -ge 0 -and $pattern.IndexOf('}') -ge 0)
            $patterns = if ($useBrace) { Expand-PhpZipBraces $pattern } else { @($pattern) }
            $cwd = Get-PhpCwd
            $found = [System.Collections.Generic.List[string]]::new()
            $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
            foreach ($p in $patterns) {
                if ($p.IndexOfAny([char[]]@('*','?','[')) -lt 0) {
                    $exactF = Resolve-PhpFilesystemPath $p $false
                    if ([IO.File]::Exists($exactF)) {
                        if ($seen.Add($p)) { [void]$found.Add($p) }
                        continue
                    }
                }
                $lastSep = $p.LastIndexOfAny([char[]]@('/','\'))
                $dirPart = if ($lastSep -ge 0) { $p.Substring(0, $lastSep) } else { '' }
                $sepChar = if ($lastSep -ge 0) { $p[$lastSep] } else { '/' }
                $filePat = if ($lastSep -ge 0) { $p.Substring($lastSep + 1) } else { $p }
                if ([string]::IsNullOrEmpty($filePat)) { continue }
                $searchDir = if ([string]::IsNullOrEmpty($dirPart)) { $cwd } else { Resolve-PhpFilesystemPath $dirPart $false }
                if (-not [IO.Directory]::Exists($searchDir)) { continue }
                $regexEsc = '^' + [regex]::Escape($filePat).Replace('\*', '.*').Replace('\?', '.') + '$'
                $rx = [regex]::new($regexEsc, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
                $allFiles = [IO.Directory]::GetFiles($searchDir)
                [Array]::Sort($allFiles, [System.StringComparer]::Ordinal)
                foreach ($fullFile in $allFiles) {
                    $baseName = [IO.Path]::GetFileName($fullFile)
                    if ($rx.IsMatch($baseName)) {
                        $dispPath = if ([string]::IsNullOrEmpty($dirPart)) { $baseName } else { $dirPart.TrimEnd('/','\') + $sepChar + $baseName }
                        if ($seen.Add($dispPath)) { [void]$found.Add($dispPath) }
                    }
                }
            }
            return $found.ToArray()
        }
        function Parse-PhpZipAddOptions($optVal) {
            $res = @{
                AddPath = ''
                RemoveAllPath = $false
                RemovePath = ''
                HasCompMethod = $false; CompMethod = 0; CompFlags = 0
                HasEncMethod = $false; EncMethod = 0; EncPassword = $null
                HasFlags = $false; Flags = 8192
            }
            if (Is-PhpArray $optVal) {
                foreach ($k in $optVal.Items.Keys) {
                    $ks = Get-PhpKeyHostText $k
                    $v = $optVal.Items[$k]; if (Is-PhpRefCell $v) { $v = $v.Value }
                    switch ($ks) {
                        'add_path' { $res.AddPath = Get-PhpHostText $v }
                        'remove_all_path' { $res.RemoveAllPath = [bool](Is-Truthy $v) }
                        'remove_path' { $res.RemovePath = Get-PhpHostText $v }
                        'comp_method' { $res.HasCompMethod = $true; $res.CompMethod = [int](Convert-PhpCast $v 'int') }
                        'comp_flags' { $res.CompFlags = [int](Convert-PhpCast $v 'int') }
                        'enc_method' { $res.HasEncMethod = $true; $res.EncMethod = [int](Convert-PhpCast $v 'int') }
                        'enc_password' { if ($null -ne $v) { $res.EncPassword = Get-PhpHostText $v } }
                        'flags' { $res.HasFlags = $true; $res.Flags = [int](Convert-PhpCast $v 'int') }
                    }
                }
            }
            return $res
        }
        function Format-PhpZipEntryName([string]$rawFile, $opts) {
            $name = $rawFile
            if ($opts.RemoveAllPath) {
                $name = [IO.Path]::GetFileName($rawFile)
            } elseif (-not [string]::IsNullOrEmpty($opts.RemovePath)) {
                $normN = $name.Replace('\', '/')
                $rp = $opts.RemovePath.Replace('\', '/')
                if ($normN.StartsWith($rp, [System.StringComparison]::Ordinal)) {
                    $name = $name.Substring($rp.Length).TrimStart('/','\')
                }
            }
            if (-not [string]::IsNullOrEmpty($opts.AddPath)) {
                $name = $opts.AddPath.Replace('\', '/') + $name.Replace('\', '/').TrimStart('/')
            }
            return $name
        }
        function Invoke-PhpZipCloseWithCallbacks($self, $za) {
            if ($self.PSObject.Properties['ZipIsClosing'] -and [bool]$self.ZipIsClosing) {
                Throw-PhpError 'Error' 'ZipArchive::close(): Can not call close recursively'
            }
            $prevProg = $script:ALLPhpZipActiveProg
            $prevCancel = $script:ALLPhpZipActiveCancel
            $self | Add-Member -NotePropertyName ZipIsClosing -NotePropertyValue $true -Force
            try {
                $progCb = $null
                if ($self.PSObject.Properties['ZipProgressCallback'] -and $null -ne $self.ZipProgressCallback) {
                    $script:ALLPhpZipActiveProg = [pscustomobject]@{
                        UserCb = $self.ZipProgressCallback
                        Rate = if ($self.PSObject.Properties['ZipProgressRate']) { [double]$self.ZipProgressRate } else { 0.0 }
                        LastReported = -1.0
                    }
                    $progCb = [Action[double]]{
                        param([double]$val)
                        $st = $script:ALLPhpZipActiveProg
                        if ($null -eq $st) { return }
                        if ($val -eq 0.0 -or $val -eq 1.0 -or $st.Rate -le 0.0 -or (($val - $st.LastReported) -ge $st.Rate)) {
                            if ($st.LastReported -eq $val -and ($val -eq 0.0 -or $val -eq 1.0)) { return }
                            $st.LastReported = $val
                            [void](Invoke-PhpValueCallable $st.UserCb @([double]$val))
                        }
                    }
                }
                $cancCb = $null
                if ($self.PSObject.Properties['ZipCancelCallback'] -and $null -ne $self.ZipCancelCallback) {
                    $script:ALLPhpZipActiveCancel = $self.ZipCancelCallback
                    $cancCb = [Func[bool]]{
                        $cb = $script:ALLPhpZipActiveCancel
                        if ($null -eq $cb) { return $false }
                        $cv = Invoke-PhpValueCallable $cb @()
                        if ($null -eq $cv) { return $false }
                        if ($cv -is [bool]) { return [bool]$cv }
                        return ([long](Convert-PhpCast $cv 'int') -ne 0)
                    }
                }
                $ok = [bool]$za.Close($progCb, $cancCb)
                $self | Add-Member -NotePropertyName ZipProgressCallback -NotePropertyValue $null -Force
                $self | Add-Member -NotePropertyName ZipCancelCallback -NotePropertyValue $null -Force
                return $ok
            } finally {
                $self | Add-Member -NotePropertyName ZipIsClosing -NotePropertyValue $false -Force
                $script:ALLPhpZipActiveProg = $prevProg
                $script:ALLPhpZipActiveCancel = $prevCancel
            }
        }
        function Invoke-PhpZipArchiveOp([string]$op, $evalArgs) {
            if ($op -ceq 'ZipArchive::isCompressionMethodSupported') {
                $m = [int](Convert-PhpCast $evalArgs[1] 'int')
                $enc = if ($evalArgs.Count -ge 3) { [bool](Is-Truthy $evalArgs[2]) } else { $true }
                return [AllPhp.ZipRuntime.PhpZipArchive]::IsCompressionSupported($m, $enc)
            }
            if ($op -ceq 'ZipArchive::isEncryptionMethodSupported') {
                $m = [int](Convert-PhpCast $evalArgs[1] 'int')
                $enc = if ($evalArgs.Count -ge 3) { [bool](Is-Truthy $evalArgs[2]) } else { $true }
                return [AllPhp.ZipRuntime.PhpZipArchive]::IsEncryptionSupported($m, $enc)
            }
            $self = $evalArgs[1]
            $za = Get-PhpZipArchiveState $self
            switch ($op) {
                'ZipArchive::getProp' {
                    $pn = Get-PhpHostText $evalArgs[2]
                    switch ($pn) {
                        'lastId' { return [long]$za.LastId }
                        'status' { return [long]$za.Status }
                        'statusSys' { return [long]$za.StatusSys }
                        'numFiles' { return [long]$za.NumFiles }
                        'filename' { return (To-PhpBytes ([string]$za.Filename)) }
                        'comment' { return (To-PhpBytes ([string]$za.ArchiveCommentText)) }
                    }
                    return $null
                }
                'ZipArchive::setPropError' {
                    $pn = Get-PhpHostText $evalArgs[2]
                    Throw-PhpError 'Error' ('Cannot write read-only property ZipArchive::$' + $pn)
                }
                'ZipArchive::closeOnDestroy' {
                    if ($za.IsOpen) {
                        $okD = Invoke-PhpZipCloseWithCallbacks $self $za
                        if (-not $okD -and $za.Status -eq 11) {
                            Write-PhpDiagnostic 2 'ZipArchive::close(): No such file or directory'
                        }
                    }
                    return $null
                }
                'ZipArchive::open' {
                    $fnRaw = Get-PhpHostText $evalArgs[2]
                    $flags = [int](Convert-PhpCast $evalArgs[3] 'int')
                    if ([string]::IsNullOrEmpty($fnRaw)) {
                        Throw-PhpError 'ValueError' 'ZipArchive::open(): Argument #1 ($filename) must not be empty'
                    }
                    if ($fnRaw.IndexOf([char]0) -ge 0) {
                        Throw-PhpError 'ValueError' 'ZipArchive::open(): Argument #1 ($filename) must not contain any null bytes'
                    }
                    $self | Add-Member -NotePropertyName ZipProgressCallback -NotePropertyValue $null -Force
                    $self | Add-Member -NotePropertyName ZipCancelCallback -NotePropertyValue $null -Force
                    $resolved = Resolve-PhpFilesystemPath $fnRaw $true
                    if (($flags -band 8) -eq 0 -and ($flags -band 4) -eq 0 -and [IO.File]::Exists($resolved)) {
                        try {
                            if (([IO.FileInfo]::new($resolved)).Length -eq 0) {
                                Write-PhpDiagnostic 8192 'ZipArchive::open(): Using empty file as ZipArchive is deprecated'
                            }
                        } catch {}
                    }
                    $rc = $za.Open($resolved, $flags)
                    if ($rc -eq 0) { return $true }
                    return [long]$rc
                }
                'ZipArchive::setPassword' {
                    $pw = Get-PhpHostText $evalArgs[2]
                    return [bool]$za.SetPassword($pw)
                }
                'ZipArchive::close' {
                    if (-not $za.IsOpen) {
                        Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object'
                    }
                    $okC = Invoke-PhpZipCloseWithCallbacks $self $za
                    if (-not $okC -and $za.Status -eq 11) {
                        $errP = if (-not [string]::IsNullOrEmpty($za.LastErrorEntryName)) { $za.LastErrorEntryName } else { $za.Filename }
                        Write-PhpDiagnostic 2 ('ZipArchive::close(): ' + $errP + ': No such file or directory')
                    }
                    return $okC
                }
                'ZipArchive::clearError' {
                    $za.Status = 0
                    $za.StatusSys = 0
                    return $null
                }
                'ZipArchive::getStatusString' {
                    return (To-PhpBytes ([AllPhp.ZipRuntime.ZipConstants]::GetErrorString($za.Status)))
                }
                'ZipArchive::addEmptyDir' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    $fl = [int](Convert-PhpCast $evalArgs[3] 'int')
                    [byte[]]$dnBytes = (ConvertTo-PhpBuiltinBytes $evalArgs[2] 'ZipArchive::addEmptyDir' 1 'dirname').ToArray()
                    $dn = [AllPhp.ZipRuntime.PhpZipArchive]::DecodeNameBytes($dnBytes, $fl)
                    return [bool]$za.AddEmptyDir($dn, $fl)
                }
                'ZipArchive::addFromString' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    $fl = [int](Convert-PhpCast $evalArgs[4] 'int')
                    [byte[]]$nameBytes = (ConvertTo-PhpBuiltinBytes $evalArgs[2] 'ZipArchive::addFromString' 1 'name').ToArray()
                    $name = [AllPhp.ZipRuntime.PhpZipArchive]::DecodeNameBytes($nameBytes, $fl)
                    [byte[]]$data = (ConvertTo-PhpBuiltinBytes $evalArgs[3] 'ZipArchive::addFromString' 2 'content').ToArray()
                    return [bool]$za.AddFromString($name, $data, $fl)
                }
                'ZipArchive::addFile' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    $fpRaw = Get-PhpHostText $evalArgs[2]
                    $enRaw = Get-PhpHostText $evalArgs[3]
                    $st = [long](Convert-PhpCast $evalArgs[4] 'int')
                    $ln = [long](Convert-PhpCast $evalArgs[5] 'int')
                    $fl = [int](Convert-PhpCast $evalArgs[6] 'int')
                    if ([string]::IsNullOrEmpty($fpRaw) -or $fpRaw.IndexOf([char]0) -ge 0) {
                        return $false
                    }
                    $entryName = if ([string]::IsNullOrEmpty($enRaw)) { $fpRaw } else { $enRaw }
                    $resolved = Resolve-PhpFilesystemPath $fpRaw $false
                    if (-not [IO.File]::Exists($resolved)) {
                        Write-PhpDiagnostic 2 'ZipArchive::addFile(): No such file or directory'
                        return $false
                    }
                    return [bool]$za.AddFile($resolved, $entryName, $st, $ln, $fl)
                }
                'ZipArchive::replaceFile' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    $fpRaw = Get-PhpHostText $evalArgs[2]
                    $idxL = [long](Convert-PhpCast $evalArgs[3] 'int')
                    if ($idxL -lt 0 -or $idxL -gt [int]::MaxValue) { $za.Status = 18; return $false }
                    $idx = [int]$idxL
                    $st = [long](Convert-PhpCast $evalArgs[4] 'int')
                    $ln = [long](Convert-PhpCast $evalArgs[5] 'int')
                    $fl = [int](Convert-PhpCast $evalArgs[6] 'int')
                    if ([string]::IsNullOrEmpty($fpRaw) -or $fpRaw.IndexOf([char]0) -ge 0) {
                        return $false
                    }
                    $resolved = Resolve-PhpFilesystemPath $fpRaw $false
                    if (-not [IO.File]::Exists($resolved)) {
                        Write-PhpDiagnostic 2 'ZipArchive::replaceFile(): No such file or directory'
                        return $false
                    }
                    return [bool]$za.ReplaceFile($resolved, $idx, $st, $ln, $fl)
                }
                'ZipArchive::addGlob' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    $pat = Get-PhpHostText $evalArgs[2]
                    $gFlags = [int](Convert-PhpCast $evalArgs[3] 'int')
                    $opts = Parse-PhpZipAddOptions $evalArgs[4]
                    $normG = $pat.Replace('\', '/')
                    $lastSlG = $normG.LastIndexOf('/')
                    $dirG = if ($lastSlG -ge 0) { $normG.Substring(0, $lastSlG) } else { '' }
                    $searchDirG = if ([string]::IsNullOrEmpty($dirG)) { (Get-PhpCwd) } else { Resolve-PhpFilesystemPath $dirG $false }
                    if (-not (Test-PhpOpenBasedir $searchDirG 'ZipArchive::addGlob' $true)) {
                        return $false
                    }
                    if ($opts.AddPath.Length -gt 255) {
                        Write-PhpDiagnostic 2 ('ZipArchive::addGlob(): Entry name too long (max: 255, ' + $opts.AddPath.Length + ' given)')
                        return $false
                    }
                    $matched = Resolve-PhpZipGlobFiles $pat $gFlags
                    $outArr = New-PhpArray
                    foreach ($mf in $matched) {
                        $fullM = Resolve-PhpFilesystemPath $mf $false
                        $entryName = Format-PhpZipEntryName $mf $opts
                        if ($entryName.Length -gt 255) {
                            Write-PhpDiagnostic 2 ('ZipArchive::addGlob(): Entry name too long (max: 255, ' + $entryName.Length + ' given)')
                            return $false
                        }
                        $zFl = $opts.Flags
                        if (-not $za.AddFilePreserveName($fullM, $entryName, 0, 0, $zFl)) { return $false }
                        $addedIdx = $za.LastId
                        if ($opts.HasCompMethod) { [void]$za.SetCompressionIndex($addedIdx, $opts.CompMethod, $opts.CompFlags) }
                        if ($opts.HasEncMethod) { [void]$za.SetEncryptionIndex($addedIdx, $opts.EncMethod, $opts.EncPassword) }
                        Set-PhpArrayItem $outArr $null (To-PhpBytes $mf) $true
                    }
                    return $outArr
                }
                'ZipArchive::addPattern' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    $pat = Get-PhpHostText $evalArgs[2]
                    $dirPath = Get-PhpHostText $evalArgs[3]
                    $opts = Parse-PhpZipAddOptions $evalArgs[4]
                    $rxPat = $pat
                    $rxOpts = [System.Text.RegularExpressions.RegexOptions]::None
                    if ($pat.Length -ge 2) {
                        $delim = $pat[0]
                        $lastD = $pat.LastIndexOf($delim)
                        if ($lastD -gt 0) {
                            $rxPat = $pat.Substring(1, $lastD - 1)
                            $mods = $pat.Substring($lastD + 1)
                            if ($mods.IndexOf('i') -ge 0) { $rxOpts = $rxOpts -bor [System.Text.RegularExpressions.RegexOptions]::IgnoreCase }
                            if ($mods.IndexOf('m') -ge 0) { $rxOpts = $rxOpts -bor [System.Text.RegularExpressions.RegexOptions]::Multiline }
                            if ($mods.IndexOf('s') -ge 0) { $rxOpts = $rxOpts -bor [System.Text.RegularExpressions.RegexOptions]::Singleline }
                        }
                    }
                    $rx = $null
                    try { $rx = [regex]::new($rxPat, $rxOpts) } catch { return $false }
                    $resolvedDir = Resolve-PhpFilesystemPath $dirPath $false
                    if (-not (Test-PhpOpenBasedir $resolvedDir 'ZipArchive::addPattern' $true)) { return $false }
                    if (-not [IO.Directory]::Exists($resolvedDir)) { return $false }
                    $files = [IO.Directory]::GetFiles($resolvedDir)
                    [Array]::Sort($files, [System.StringComparer]::Ordinal)
                    $outArr = New-PhpArray
                    foreach ($ff in $files) {
                        $bn = [IO.Path]::GetFileName($ff)
                        $relPath = if ($dirPath -eq '.' -or $dirPath -eq '') { $bn } else { $dirPath.TrimEnd('/','\') + '/' + $bn }
                        if ($rx.IsMatch($relPath) -or $rx.IsMatch($bn)) {
                            $entryName = Format-PhpZipEntryName $relPath $opts
                            if ($entryName.Length -gt 255) {
                                Write-PhpDiagnostic 2 ('ZipArchive::addPattern(): Entry name too long (max: 255, ' + $entryName.Length + ' given)')
                                return $false
                            }
                            $zFl = $opts.Flags
                            if (-not $za.AddFilePreserveName($ff, $entryName, 0, 0, $zFl)) { return $false }
                            $addedIdx = $za.LastId
                            if ($opts.HasCompMethod) { [void]$za.SetCompressionIndex($addedIdx, $opts.CompMethod, $opts.CompFlags) }
                            if ($opts.HasEncMethod) { [void]$za.SetEncryptionIndex($addedIdx, $opts.EncMethod, $opts.EncPassword) }
                            Set-PhpArrayItem $outArr $null (To-PhpBytes $relPath) $true
                        }
                    }
                    return $outArr
                }
                'ZipArchive::renameIndex' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    $idxL = [long](Convert-PhpCast $evalArgs[2] 'int')
                    if ($idxL -lt 0 -or $idxL -gt [int]::MaxValue) { $za.Status = 18; return $false }
                    return [bool]$za.RenameIndex([int]$idxL, (Get-PhpHostText $evalArgs[3]))
                }
                'ZipArchive::renameName' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    return [bool]$za.RenameName((Get-PhpHostText $evalArgs[2]), (Get-PhpHostText $evalArgs[3]))
                }
                'ZipArchive::setArchiveComment' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    [byte[]]$cBytes = (ConvertTo-PhpBuiltinBytes $evalArgs[2] 'ZipArchive::setArchiveComment' 1 'comment').ToArray()
                    if ($cBytes.Length -ge 65535) {
                        Throw-PhpError 'ValueError' 'ZipArchive::setArchiveComment(): Argument #1 ($comment) must be less than 65535 bytes'
                    }
                    return [bool]$za.SetArchiveComment((Get-PhpHostText $evalArgs[2]))
                }
                'ZipArchive::getArchiveComment' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    $r = $za.GetArchiveComment([int](Convert-PhpCast $evalArgs[2] 'int'))
                    if ($null -eq $r) { return $false }
                    return (To-PhpBytes $r)
                }
                'ZipArchive::setArchiveFlag' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    return [bool]$za.SetArchiveFlag([int](Convert-PhpCast $evalArgs[2] 'int'), [int](Convert-PhpCast $evalArgs[3] 'int'))
                }
                'ZipArchive::getArchiveFlag' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    return [long]$za.GetArchiveFlag([int](Convert-PhpCast $evalArgs[2] 'int'), [int](Convert-PhpCast $evalArgs[3] 'int'))
                }
                'ZipArchive::setCommentIndex' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    $idxL = [long](Convert-PhpCast $evalArgs[2] 'int')
                    if ($idxL -lt 0 -or $idxL -gt [int]::MaxValue) { $za.Status = 18; return $false }
                    [byte[]]$cBytes = (ConvertTo-PhpBuiltinBytes $evalArgs[3] 'ZipArchive::setCommentIndex' 2 'comment').ToArray()
                    if ($cBytes.Length -ge 65535) {
                        Throw-PhpError 'ValueError' 'ZipArchive::setCommentIndex(): Argument #2 ($comment) must be less than 65535 bytes'
                    }
                    return [bool]$za.SetCommentIndex([int]$idxL, (Get-PhpHostText $evalArgs[3]))
                }
                'ZipArchive::setCommentName' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    $cn = Get-PhpHostText $evalArgs[2]
                    if ([string]::IsNullOrEmpty($cn)) {
                        Throw-PhpError 'ValueError' 'ZipArchive::setCommentName(): Argument #1 ($name) must not be empty'
                    }
                    [byte[]]$cBytes = (ConvertTo-PhpBuiltinBytes $evalArgs[3] 'ZipArchive::setCommentName' 2 'comment').ToArray()
                    if ($cBytes.Length -ge 65535) {
                        Throw-PhpError 'ValueError' 'ZipArchive::setCommentName(): Argument #2 ($comment) must be less than 65535 bytes'
                    }
                    return [bool]$za.SetCommentName($cn, (Get-PhpHostText $evalArgs[3]))
                }
                'ZipArchive::setMtimeIndex' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    $idxL = [long](Convert-PhpCast $evalArgs[2] 'int')
                    if ($idxL -lt 0 -or $idxL -gt [int]::MaxValue) { $za.Status = 18; return $false }
                    return [bool]$za.SetMtimeIndex([int]$idxL, [long](Convert-PhpCast $evalArgs[3] 'int'))
                }
                'ZipArchive::setMtimeName' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    return [bool]$za.SetMtimeName((Get-PhpHostText $evalArgs[2]), [long](Convert-PhpCast $evalArgs[3] 'int'))
                }
                'ZipArchive::getCommentIndex' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    $idxL = [long](Convert-PhpCast $evalArgs[2] 'int')
                    if ($idxL -lt 0 -or $idxL -gt [int]::MaxValue) { $za.Status = 18; return $false }
                    $r = $za.GetCommentIndex([int]$idxL, [int](Convert-PhpCast $evalArgs[3] 'int'))
                    if ($null -eq $r) { return $false }
                    return (To-PhpBytes $r)
                }
                'ZipArchive::getCommentName' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    $cn = Get-PhpHostText $evalArgs[2]
                    if ([string]::IsNullOrEmpty($cn)) {
                        Throw-PhpError 'ValueError' 'ZipArchive::getCommentName(): Argument #1 ($name) must not be empty'
                    }
                    $r = $za.GetCommentName($cn, [int](Convert-PhpCast $evalArgs[3] 'int'))
                    if ($null -eq $r) { return $false }
                    return (To-PhpBytes $r)
                }
                'ZipArchive::deleteIndex' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    $idxL = [long](Convert-PhpCast $evalArgs[2] 'int')
                    if ($idxL -lt 0 -or $idxL -gt [int]::MaxValue) { $za.Status = 18; return $false }
                    return [bool]$za.DeleteIndex([int]$idxL)
                }
                'ZipArchive::deleteName' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    return [bool]$za.DeleteName((Get-PhpHostText $evalArgs[2]))
                }
                'ZipArchive::statName' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    $st = $za.StatName((Get-PhpHostText $evalArgs[2]), [int](Convert-PhpCast $evalArgs[3] 'int'))
                    if ($null -eq $st) { return $false }
                    return (ConvertTo-PhpZipStatArray $st)
                }
                'ZipArchive::statIndex' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    $idxL = [long](Convert-PhpCast $evalArgs[2] 'int')
                    if ($idxL -lt 0 -or $idxL -gt [int]::MaxValue) { $za.Status = 18; return $false }
                    $st = $za.StatIndex([int]$idxL, [int](Convert-PhpCast $evalArgs[3] 'int'))
                    if ($null -eq $st) { return $false }
                    return (ConvertTo-PhpZipStatArray $st)
                }
                'ZipArchive::locateName' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    $idx = $za.LocateName((Get-PhpHostText $evalArgs[2]), [int](Convert-PhpCast $evalArgs[3] 'int'))
                    if ($idx -lt 0) { return $false }
                    return [long]$idx
                }
                'ZipArchive::getNameIndex' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    $idxL = [long](Convert-PhpCast $evalArgs[2] 'int')
                    if ($idxL -lt 0 -or $idxL -gt [int]::MaxValue) { $za.Status = 18; return $false }
                    $gFlags = [int](Convert-PhpCast $evalArgs[3] 'int')
                    if (($gFlags -band 64) -ne 0) {
                        $nb = $za.GetNameIndexBytes([int]$idxL, $gFlags)
                        if ($null -eq $nb) { return $false }
                        return ([AllPhp.ByteValues.PhpBytes]::FromBytes($nb))
                    }
                    $nm = $za.GetNameIndex([int]$idxL, $gFlags)
                    if ($null -eq $nm) { return $false }
                    return (To-PhpBytes $nm)
                }
                'ZipArchive::unchangeArchive' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    return [bool]$za.UnchangeArchive()
                }
                'ZipArchive::unchangeAll' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    return [bool]$za.UnchangeAll()
                }
                'ZipArchive::unchangeIndex' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    $idxL = [long](Convert-PhpCast $evalArgs[2] 'int')
                    if ($idxL -lt 0 -or $idxL -gt [int]::MaxValue) { $za.Status = 18; return $false }
                    return [bool]$za.UnchangeIndex([int]$idxL)
                }
                'ZipArchive::unchangeName' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    return [bool]$za.UnchangeName((Get-PhpHostText $evalArgs[2]))
                }
                'ZipArchive::extractTo' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    $pathto = Get-PhpHostText $evalArgs[2]
                    if ([string]::IsNullOrEmpty($pathto)) { return $false }
                    $destDir = Resolve-PhpFilesystemPath $pathto $true
                    $filesArg = $evalArgs[3]
                    [string[]]$fileList = $null
                    if ($null -ne $filesArg) {
                        if (Is-PhpArray $filesArg) {
                            $tmpL = [System.Collections.Generic.List[string]]::new()
                            foreach ($fk in $filesArg.Items.Keys) {
                                $fv = $filesArg.Items[$fk]; if (Is-PhpRefCell $fv) { $fv = $fv.Value }
                                [void]$tmpL.Add((Get-PhpHostText $fv))
                            }
                            $fileList = $tmpL.ToArray()
                        } else {
                            $fileList = [string[]]@((Get-PhpHostText $filesArg))
                        }
                    }
                    $okExt = [bool]$za.ExtractTo($destDir, $fileList)
                    if (-not $okExt -and $za.Status -eq 7) {
                        $errEntry = if (-not [string]::IsNullOrEmpty($za.LastErrorEntryName)) { $za.LastErrorEntryName } else { 'entry' }
                        Write-PhpDiagnostic 2 ('ZipArchive::extractTo(): Cannot extract "' + $errEntry + '": "CRC error"')
                    }
                    return $okExt
                }
                'ZipArchive::getFromName' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    $bs = $za.GetFromName((Get-PhpHostText $evalArgs[2]), [long](Convert-PhpCast $evalArgs[3] 'int'), [int](Convert-PhpCast $evalArgs[4] 'int'))
                    if ($null -eq $bs) {
                        if ($za.Status -eq 7) { Write-PhpDiagnostic 2 'ZipArchive::getFromName(): Cannot read entry: CRC error' }
                        return $false
                    }
                    return ([AllPhp.ByteValues.PhpBytes]::FromBytes($bs))
                }
                'ZipArchive::getFromIndex' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    $idxL = [long](Convert-PhpCast $evalArgs[2] 'int')
                    if ($idxL -lt 0 -or $idxL -gt [int]::MaxValue) { $za.Status = 18; return $false }
                    $bs = $za.GetFromIndex([int]$idxL, [long](Convert-PhpCast $evalArgs[3] 'int'), [int](Convert-PhpCast $evalArgs[4] 'int'))
                    if ($null -eq $bs) {
                        if ($za.Status -eq 7) { Write-PhpDiagnostic 2 'ZipArchive::getFromIndex(): Cannot read entry: CRC error' }
                        return $false
                    }
                    return ([AllPhp.ByteValues.PhpBytes]::FromBytes($bs))
                }
                'ZipArchive::setExternalAttributesName' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    return [bool]$za.SetExternalAttributesName((Get-PhpHostText $evalArgs[2]), [int](Convert-PhpCast $evalArgs[3] 'int'), [uint32]([long](Convert-PhpCast $evalArgs[4] 'int') -band 0xFFFFFFFFL))
                }
                'ZipArchive::setExternalAttributesIndex' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    $idxL = [long](Convert-PhpCast $evalArgs[2] 'int')
                    if ($idxL -lt 0 -or $idxL -gt [int]::MaxValue) { $za.Status = 18; return $false }
                    return [bool]$za.SetExternalAttributesIndex([int]$idxL, [int](Convert-PhpCast $evalArgs[3] 'int'), [uint32]([long](Convert-PhpCast $evalArgs[4] 'int') -band 0xFFFFFFFFL))
                }
                'ZipArchive::getExternalAttributesName' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    $eaName = Get-PhpHostText $evalArgs[2]
                    if ([string]::IsNullOrEmpty($eaName)) {
                        Throw-PhpError 'ValueError' 'ZipArchive::getExternalAttributesName(): Argument #1 ($name) must not be empty'
                    }
                    [int]$opsys = 0; [uint32]$attr = 0
                    $ok = $za.GetExternalAttributesName($eaName, [ref]$opsys, [ref]$attr, [int](Convert-PhpCast $evalArgs[3] 'int'))
                    if (-not $ok) { return $false }
                    $rArr = New-PhpArray
                    Set-PhpArrayItem $rArr ([long]0) ([long]$opsys) $false
                    Set-PhpArrayItem $rArr ([long]1) ([long]$attr) $false
                    return $rArr
                }
                'ZipArchive::getExternalAttributesIndex' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    $idxL = [long](Convert-PhpCast $evalArgs[2] 'int')
                    if ($idxL -lt 0 -or $idxL -gt [int]::MaxValue) { $za.Status = 18; return $false }
                    [int]$opsys = 0; [uint32]$attr = 0
                    $ok = $za.GetExternalAttributesIndex([int]$idxL, [ref]$opsys, [ref]$attr, [int](Convert-PhpCast $evalArgs[3] 'int'))
                    if (-not $ok) { return $false }
                    $rArr = New-PhpArray
                    Set-PhpArrayItem $rArr ([long]0) ([long]$opsys) $false
                    Set-PhpArrayItem $rArr ([long]1) ([long]$attr) $false
                    return $rArr
                }
                'ZipArchive::setCompressionName' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    return [bool]$za.SetCompressionName((Get-PhpHostText $evalArgs[2]), [int](Convert-PhpCast $evalArgs[3] 'int'), [int](Convert-PhpCast $evalArgs[4] 'int'))
                }
                'ZipArchive::setCompressionIndex' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    $idxL = [long](Convert-PhpCast $evalArgs[2] 'int')
                    if ($idxL -lt 0 -or $idxL -gt [int]::MaxValue) { $za.Status = 18; return $false }
                    return [bool]$za.SetCompressionIndex([int]$idxL, [int](Convert-PhpCast $evalArgs[3] 'int'), [int](Convert-PhpCast $evalArgs[4] 'int'))
                }
                'ZipArchive::setEncryptionName' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    $pw = if ($evalArgs.Count -ge 5 -and $null -ne $evalArgs[4]) { Get-PhpHostText $evalArgs[4] } else { $null }
                    return [bool]$za.SetEncryptionName((Get-PhpHostText $evalArgs[2]), [int](Convert-PhpCast $evalArgs[3] 'int'), $pw)
                }
                'ZipArchive::setEncryptionIndex' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    $idxL = [long](Convert-PhpCast $evalArgs[2] 'int')
                    if ($idxL -lt 0 -or $idxL -gt [int]::MaxValue) { $za.Status = 18; return $false }
                    $pw = if ($evalArgs.Count -ge 5 -and $null -ne $evalArgs[4]) { Get-PhpHostText $evalArgs[4] } else { $null }
                    return [bool]$za.SetEncryptionIndex([int]$idxL, [int](Convert-PhpCast $evalArgs[3] 'int'), $pw)
                }
                'ZipArchive::registerProgressCallback' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    $rate = [double](Convert-PhpCast $evalArgs[2] 'float')
                    $cb = $evalArgs[3]
                    $self | Add-Member -NotePropertyName ZipProgressRate -NotePropertyValue $rate -Force
                    $self | Add-Member -NotePropertyName ZipProgressCallback -NotePropertyValue $cb -Force
                    return $true
                }
                'ZipArchive::registerCancelCallback' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    $cb = $evalArgs[2]
                    $self | Add-Member -NotePropertyName ZipCancelCallback -NotePropertyValue $cb -Force
                    return $true
                }
                'ZipArchive::getStreamIndex' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    $idxL = [long](Convert-PhpCast $evalArgs[2] 'int')
                    if ($idxL -lt 0 -or $idxL -gt [int]::MaxValue) { $za.Status = 18; return $false }
                    $fl = [int](Convert-PhpCast $evalArgs[3] 'int')
                    $zs = $za.GetStreamIndex([int]$idxL, $fl)
                    if ($null -eq $zs) { return $false }
                    return (New-PhpZipEntryStreamResource $zs $zs.EntryName 'rb' $false)
                }
                'ZipArchive::getStreamName' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    $nm = Get-PhpHostText $evalArgs[2]
                    $fl = [int](Convert-PhpCast $evalArgs[3] 'int')
                    $idx = $za.LocateName($nm, $fl)
                    if ($idx -lt 0) { return $false }
                    $zs = $za.GetStreamIndex($idx, $fl)
                    if ($null -eq $zs) { return $false }
                    return (New-PhpZipEntryStreamResource $zs $zs.EntryName 'rb' $false)
                }
                'ZipArchive::count' {
                    if (-not $za.IsOpen) { Throw-PhpError 'ValueError' 'Invalid or uninitialized Zip object' }
                    return [long]$za.NumFiles
                }
            }
            return $false
        }
        function Test-PhpSxeObject($val) {
            if ($null -eq $val -or -not (Is-PhpObject $val)) { return $false }
            if ($val.PSObject.Properties['SxeState'] -and $null -ne $val.SxeState) { return $true }
            return ($state.PreludeLoaded -and (Test-PhpInstanceOf ([string]$val.Class) 'SimpleXMLElement'))
        }
        function Get-PhpSxeState($obj) {
            if ($null -ne $obj -and $obj.PSObject.Properties['SxeState'] -and $null -ne $obj.SxeState) {
                return $obj.SxeState
            }
            return $null
        }
        function New-PhpSxeObject($sxeNode, [string]$className = 'SimpleXMLElement') {
            if ($null -eq $sxeNode) { return $null }
            Ensure-PhpPrelude
            $useCls = if ([string]::IsNullOrEmpty($className)) { 'SimpleXMLElement' } else { $className }
            if (-not $state.Classes.ContainsKey($useCls)) { [void](Invoke-PhpAutoload $useCls) }
            $resolvedCls = if ($state.Classes.ContainsKey($useCls)) { $useCls } else { 'SimpleXMLElement' }
            $obj = [pscustomobject]@{
                PhpType = 'object'
                Id = (New-PhpObjectId)
                Class = $resolvedCls
                Props = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                PrivateProps = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                UnsetProps = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
            }
            $obj | Add-Member -NotePropertyName SxeState -NotePropertyValue $sxeNode -Force
            if (-not $state.ParsingInternalPrelude) { [void]$state.TrackedObjects.Add($obj) }
            return $obj
        }
        function Emit-PhpSimpleXmlParseErrors($errors, [string]$caller) {
            if ($null -eq $errors -or $errors.Count -eq 0) { return }
            $useInternal = ($state.ContainsKey('LibXmlUseInternalErrors') -and [bool]$state['LibXmlUseInternalErrors'])
            if ($useInternal) {
                if (-not $state.ContainsKey('LibXmlErrors') -or $null -eq $state['LibXmlErrors']) {
                    $state['LibXmlErrors'] = [System.Collections.Generic.List[object]]::new()
                }
                foreach ($er in $errors) {
                    $lxObj = [pscustomobject]@{
                        PhpType = 'object'; Id = (New-PhpObjectId); Class = 'LibXMLError'
                        Props = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                        PrivateProps = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                        UnsetProps = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                    }
                    $lxObj.Props['level'] = [long]$er.Level
                    $lxObj.Props['code'] = [long]$er.Code
                    $lxObj.Props['column'] = [long]$er.Column
                    $lxObj.Props['message'] = To-PhpBytes ([string]$er.Message + "`n")
                    $lxObj.Props['file'] = To-PhpBytes ([string]$er.File)
                    $lxObj.Props['line'] = [long]$er.Line
                    [void]$state['LibXmlErrors'].Add($lxObj)
                }
            } else {
                foreach ($er in $errors) {
                    Write-PhpDiagnostic 2 ($caller + '(): Entity: line ' + $er.Line + ': parser error : ' + $er.Message)
                }
            }
        }
        function Get-PhpSxeWriteProperty($obj, [string]$propName) {
            $sxe = Get-PhpSxeState $obj
            if ($null -eq $sxe -or $sxe.Kind -eq [AllPhp.SimpleXmlRuntime.SxeNodeKind]::Uninitialized) {
                Throw-PhpError 'Error' 'SimpleXMLElement is not properly initialized'
            }
            $sub = $sxe.GetPropertyForWrite($propName)
            if ($null -eq $sub) { return $null }
            return (New-PhpSxeObject $sub ([string]$obj.Class))
        }
        function Get-PhpSxeWriteIndex($obj, $key, [bool]$append) {
            $sxe = Get-PhpSxeState $obj
            if ($null -eq $sxe -or $sxe.Kind -eq [AllPhp.SimpleXmlRuntime.SxeNodeKind]::Uninitialized) {
                Throw-PhpError 'Error' 'SimpleXMLElement is not properly initialized'
            }
            if ($append -or $null -eq $key) {
                [string]$iwWarn = $null
                $sub = $sxe.GetIndexForWrite([long]-1, $true, [ref]$iwWarn)
                if (-not [string]::IsNullOrEmpty($iwWarn)) { Write-PhpDiagnostic 2 ('main(): ' + $iwWarn) }
                if ($null -eq $sub) {
                    Write-PhpDiagnostic 8 'Indirect modification of overloaded element of SimpleXMLElement has no effect'
                    return $null
                }
                return (New-PhpSxeObject $sub ([string]$obj.Class))
            }
            $pk = To-PhpKey $key $true 'SimpleXMLElement' $true
            if ($pk.IsInteger) {
                [string]$iwWarn = $null
                $sub = $sxe.GetIndexForWrite([long]$pk.IntegerValue, $false, [ref]$iwWarn)
                if (-not [string]::IsNullOrEmpty($iwWarn)) { Write-PhpDiagnostic 2 ('main(): ' + $iwWarn) }
                if ($null -eq $sub) {
                    Write-PhpDiagnostic 8 'Indirect modification of overloaded element of SimpleXMLElement has no effect'
                    return $null
                }
                return (New-PhpSxeObject $sub ([string]$obj.Class))
            }
            $ks = Get-PhpKeyHostText $pk
            $hit = $sxe.GetIndexString($ks)
            if ($null -eq $hit) { return $null }
            return (New-PhpSxeObject $hit ([string]$obj.Class))
        }
        function Get-PhpSxeIndexValue($obj, $key) {
            $sxe = Get-PhpSxeState $obj
            if ($null -eq $sxe) { return $null }
            if ($null -eq $key) { return $null }
            $pk = To-PhpKey $key $true 'SimpleXMLElement' $true
            if ($pk.IsInteger) {
                $hit = $sxe.GetIndexInt([long]$pk.IntegerValue)
                if ($null -eq $hit) { return $null }
                return (New-PhpSxeObject $hit ([string]$obj.Class))
            }
            $ks = Get-PhpKeyHostText $pk
            $hit = $sxe.GetIndexString($ks)
            if ($null -eq $hit) { return $null }
            return (New-PhpSxeObject $hit ([string]$obj.Class))
        }
        function Test-PhpSxeIndexExists($obj, $key) {
            $sxe = Get-PhpSxeState $obj
            if ($null -eq $sxe -or $null -eq $key) { return $false }
            $pk = To-PhpKey $key $true 'SimpleXMLElement' $true
            if ($pk.IsInteger) { return [bool]$sxe.IssetIndexInt([long]$pk.IntegerValue) }
            return [bool]$sxe.IssetIndexString((Get-PhpKeyHostText $pk))
        }
        function Set-PhpSxeIndexValue($obj, $key, $val, [bool]$append) {
            $sxe = Get-PhpSxeState $obj
            if ($null -eq $sxe) { return }
            $valTxt = if ($null -eq $val) { '' } else { Get-PhpHostText (To-PhpBytes $val) }
            if ($append -or $null -eq $key) {
                [string]$appErr = $null
                $okApp = $sxe.SetIndexAppend($valTxt, [ref]$appErr)
                if (-not $okApp -and -not [string]::IsNullOrEmpty($appErr)) {
                    Throw-PhpError 'ValueError' $appErr
                }
                return
            }
            $pk = To-PhpKey $key $true 'SimpleXMLElement' $true
            if ($pk.IsInteger) {
                [string]$siWarn = $null
                $sxe.SetIndexInt([long]$pk.IntegerValue, $valTxt, [ref]$siWarn)
                if (-not [string]::IsNullOrEmpty($siWarn)) { Write-PhpDiagnostic 2 ('main(): ' + $siWarn) }
            } else {
                $attrKey = Get-PhpKeyHostText $pk
                if ([string]::IsNullOrEmpty($attrKey)) {
                    Throw-PhpError 'ValueError' 'Cannot create attribute with an empty name'
                }
                $sxe.SetIndexString($attrKey, $valTxt)
            }
        }
        function Remove-PhpSxeIndex($obj, $key) {
            $sxe = Get-PhpSxeState $obj
            if ($null -eq $sxe -or $null -eq $key) { return }
            $pk = To-PhpKey $key $true 'SimpleXMLElement' $true
            if ($pk.IsInteger) {
                $sxe.UnsetIndexInt([long]$pk.IntegerValue)
            } else {
                $sxe.UnsetIndexString((Get-PhpKeyHostText $pk))
            }
        }
        function Invoke-PhpSimpleXmlOp([string]$op, $evalArgs) {
            $self = $evalArgs[1]
            if ($op -ceq 'SimpleXMLElement::__construct') {
                $dataStr = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $evalArgs[2] 'SimpleXMLElement::__construct' 1 'data')
                $optsLong = [long](Convert-PhpCast $evalArgs[3] 'int')
                if ($optsLong -gt [int]::MaxValue -or $optsLong -lt [int]::MinValue) {
                    Throw-PhpError 'Exception' 'SimpleXMLElement::__construct(): Argument #2 ($options) is invalid'
                }
                $opts = [int]$optsLong
                $isUrl = [bool](Is-Truthy $evalArgs[4])
                $ns = if ($null -eq $evalArgs[5]) { '' } else { Get-PhpHostText $evalArgs[5] }
                $isPfx = [bool](Is-Truthy $evalArgs[6])
                $clsName = [string]$self.Class
                if ($isUrl) {
                    $resolved = Resolve-PhpFilesystemPath $dataStr $false
                    if (-not [IO.File]::Exists($resolved)) {
                        Throw-PhpError 'Exception' 'String could not be parsed as XML'
                    }
                    $pr = [AllPhp.SimpleXmlRuntime.PhpSxeNode]::ParseFile($resolved, $opts, $ns, $isPfx, $clsName)
                } else {
                    $pr = [AllPhp.SimpleXmlRuntime.PhpSxeNode]::ParseString($dataStr, $opts, $ns, $isPfx, $clsName)
                }
                if ($pr.Errors.Count -gt 0) {
                    Emit-PhpSimpleXmlParseErrors $pr.Errors 'SimpleXMLElement::__construct'
                }
                if ($null -eq $pr.Node) {
                    Throw-PhpError 'Exception' 'String could not be parsed as XML'
                }
                $self | Add-Member -NotePropertyName SxeState -NotePropertyValue $pr.Node -Force
                return $null
            }
            $sxe = Get-PhpSxeState $self
            if ($op -cne 'SimpleXMLElement::__toString' -and $op -cne 'SimpleXMLElement::asXML' -and $op -cne 'SimpleXMLElement::saveXML') {
                if ($null -eq $sxe) {
                    Throw-PhpError 'Error' 'SimpleXMLElement is not properly initialized'
                }
                if ($sxe.Kind -eq [AllPhp.SimpleXmlRuntime.SxeNodeKind]::Uninitialized -and $op -cnotin @('SimpleXMLElement::getDocNamespaces','SimpleXMLElement::getNamespaces')) {
                    Throw-PhpError 'Error' 'SimpleXMLElement is not properly initialized'
                }
            }
            switch ($op) {
                'SimpleXMLElement::__toString' {
                    if ($null -eq $sxe) { return [AllPhp.ByteValues.PhpBytes]::Empty }
                    return (To-PhpBytes ([string]$sxe.GetDirectText()))
                }
                'SimpleXMLElement::count' {
                    if ($null -eq $sxe) { return [long]0 }
                    return [long]$sxe.Count()
                }
                'SimpleXMLElement::getName' {
                    if ($null -eq $sxe) { return [AllPhp.ByteValues.PhpBytes]::Empty }
                    return (To-PhpBytes ([string]$sxe.GetName()))
                }
                'SimpleXMLElement::asXML' {
                    if ($null -eq $sxe) { return $false }
                    $xmlOut = [string]$sxe.AsXmlString()
                    if ($evalArgs.Count -ge 3 -and $null -ne $evalArgs[2]) {
                        $fnRaw = Get-PhpHostText $evalArgs[2]
                        if ([string]::IsNullOrEmpty($fnRaw)) { return $false }
                        $resolved = Resolve-PhpFilesystemPath $fnRaw $true
                        try {
                            [IO.File]::WriteAllText($resolved, $xmlOut, [System.Text.UTF8Encoding]::new($false))
                            return $true
                        } catch {
                            return $false
                        }
                    }
                    return (To-PhpBytes $xmlOut)
                }
                'SimpleXMLElement::registerXPathNamespace' {
                    if ($null -eq $sxe) { return $false }
                    return [bool]$sxe.RegisterXPathNamespace((Get-PhpHostText $evalArgs[2]), (Get-PhpHostText $evalArgs[3]))
                }
                'SimpleXMLElement::xpath' {
                    if ($null -eq $sxe) { return $false }
                    [string]$errKind = $null
                    $hits = $sxe.XPath((Get-PhpHostText $evalArgs[2]), [ref]$errKind)
                    if ($errKind -ceq 'uninit') {
                        Throw-PhpError 'Error' 'SimpleXMLElement is not properly initialized'
                    }
                    if ($null -ne $errKind -and $errKind.StartsWith('non_nodeset:')) {
                        $rtName = $errKind.Substring(12)
                        Write-PhpDiagnostic 2 ("SimpleXMLElement::xpath(): XPath expression must return a node set, $rtName returned")
                        return $false
                    }
                    if ($errKind -ceq 'invalid' -or $null -eq $hits) {
                        if ($errKind -ceq 'invalid') { Write-PhpDiagnostic 2 'SimpleXMLElement::xpath(): Invalid expression' }
                        return $false
                    }
                    $arr = New-PhpArray
                    foreach ($hn in $hits) {
                        Set-PhpArrayItem $arr $null (New-PhpSxeObject $hn ([string]$self.Class)) $true
                    }
                    return $arr
                }
                'SimpleXMLElement::children' {
                    if ($null -eq $sxe) { return $null }
                    $ns = if ($null -eq $evalArgs[2]) { '' } else { Get-PhpHostText $evalArgs[2] }
                    $ip = [bool](Is-Truthy $evalArgs[3])
                    $cNode = $sxe.Children($ns, $ip)
                    if ($null -eq $cNode) { return $null }
                    return (New-PhpSxeObject $cNode ([string]$self.Class))
                }
                'SimpleXMLElement::attributes' {
                    if ($null -eq $sxe) { return $null }
                    $ns = if ($null -eq $evalArgs[2]) { '' } else { Get-PhpHostText $evalArgs[2] }
                    $ip = [bool](Is-Truthy $evalArgs[3])
                    $att = $sxe.Attributes($ns, $ip)
                    if ($null -eq $att) { return $null }
                    return (New-PhpSxeObject $att ([string]$self.Class))
                }
                'SimpleXMLElement::addChild' {
                    if ($null -eq $sxe) { return $null }
                    $qn = Get-PhpHostText $evalArgs[2]
                    if ([string]::IsNullOrEmpty($qn)) {
                        Throw-PhpError 'ValueError' 'SimpleXMLElement::addChild(): Argument #1 ($qualifiedName) must not be empty'
                    }
                    $vl = if ($evalArgs.Count -ge 4 -and $null -ne $evalArgs[3]) { Get-PhpHostText $evalArgs[3] } else { $null }
                    $hasNs = ($evalArgs.Count -ge 5 -and $null -ne $evalArgs[4])
                    $ns = if ($hasNs) { Get-PhpHostText $evalArgs[4] } else { $null }
                    [string]$warnMsg = $null
                    $ch = $sxe.AddChild($qn, $vl, $hasNs, $ns, [ref]$warnMsg)
                    if (-not [string]::IsNullOrEmpty($warnMsg)) {
                        Write-PhpDiagnostic 2 ("SimpleXMLElement::addChild(): " + $warnMsg)
                    }
                    if ($null -eq $ch) { return $null }
                    return (New-PhpSxeObject $ch ([string]$self.Class))
                }
                'SimpleXMLElement::addAttribute' {
                    if ($null -eq $sxe) { return $null }
                    $qn = Get-PhpHostText $evalArgs[2]
                    if ([string]::IsNullOrEmpty($qn)) {
                        Throw-PhpError 'ValueError' 'SimpleXMLElement::addAttribute(): Argument #1 ($qualifiedName) must not be empty'
                    }
                    $vl = Get-PhpHostText $evalArgs[3]
                    $hasNs = ($evalArgs.Count -ge 5 -and $null -ne $evalArgs[4])
                    $ns = if ($hasNs) { Get-PhpHostText $evalArgs[4] } else { $null }
                    [string]$warnMsg = $null
                    $sxe.AddAttribute($qn, $vl, $hasNs, $ns, [ref]$warnMsg)
                    if (-not [string]::IsNullOrEmpty($warnMsg)) {
                        Write-PhpDiagnostic 2 ("SimpleXMLElement::addAttribute(): " + $warnMsg)
                    }
                    return $null
                }
                'SimpleXMLElement::getNamespaces' {
                    if ($null -eq $sxe -or $sxe.Kind -eq [AllPhp.SimpleXmlRuntime.SxeNodeKind]::Uninitialized) { return $false }
                    $rec = [bool](Is-Truthy $evalArgs[2])
                    $pairs = $sxe.GetNamespaces($rec)
                    $arr = New-PhpArray
                    foreach ($kv in $pairs) { Set-PhpArrayItem $arr ([string]$kv.Key) (To-PhpBytes ([string]$kv.Value)) $false }
                    return $arr
                }
                'SimpleXMLElement::getDocNamespaces' {
                    if ($null -eq $sxe -or $sxe.Kind -eq [AllPhp.SimpleXmlRuntime.SxeNodeKind]::Uninitialized) { return $false }
                    $rec = [bool](Is-Truthy $evalArgs[2])
                    $fr = [bool](Is-Truthy $evalArgs[3])
                    $pairs = $sxe.GetDocNamespaces($rec, $fr)
                    $arr = New-PhpArray
                    foreach ($kv in $pairs) { Set-PhpArrayItem $arr ([string]$kv.Key) (To-PhpBytes ([string]$kv.Value)) $false }
                    return $arr
                }
                { $_ -in @('SimpleXMLElement::rewind','SimpleXMLIterator::rewind') } {
                    if ($null -eq $sxe) { Throw-PhpError 'Error' 'SimpleXMLElement is not properly initialized' }
                    $items = $sxe.GetIteratorItems()
                    $self | Add-Member -NotePropertyName SxeIterItems -NotePropertyValue $items -Force
                    $self | Add-Member -NotePropertyName SxeIterPos -NotePropertyValue ([int]0) -Force
                    return $null
                }
                { $_ -in @('SimpleXMLElement::valid','SimpleXMLIterator::valid') } {
                    $items = if ($self.PSObject.Properties['SxeIterItems']) { $self.SxeIterItems } else { $null }
                    $pos = if ($self.PSObject.Properties['SxeIterPos']) { [int]$self.SxeIterPos } else { 0 }
                    return ($null -ne $items -and $pos -ge 0 -and $pos -lt $items.Count)
                }
                { $_ -in @('SimpleXMLElement::current','SimpleXMLIterator::current') } {
                    $items = if ($self.PSObject.Properties['SxeIterItems']) { $self.SxeIterItems } else { $null }
                    $pos = if ($self.PSObject.Properties['SxeIterPos']) { [int]$self.SxeIterPos } else { 0 }
                    if ($null -eq $items -or $pos -lt 0 -or $pos -ge $items.Count) {
                        Throw-PhpError 'Error' 'Iterator not initialized or already consumed'
                    }
                    return (New-PhpSxeObject $items[$pos].Value ([string]$self.Class))
                }
                { $_ -in @('SimpleXMLElement::key','SimpleXMLIterator::key') } {
                    $items = if ($self.PSObject.Properties['SxeIterItems']) { $self.SxeIterItems } else { $null }
                    $pos = if ($self.PSObject.Properties['SxeIterPos']) { [int]$self.SxeIterPos } else { 0 }
                    if ($null -eq $items -or $pos -lt 0 -or $pos -ge $items.Count) {
                        Throw-PhpError 'Error' 'Iterator not initialized or already consumed'
                    }
                    return (To-PhpBytes ([string]$items[$pos].Key))
                }
                { $_ -in @('SimpleXMLElement::next','SimpleXMLIterator::next') } {
                    $pos = if ($self.PSObject.Properties['SxeIterPos']) { [int]$self.SxeIterPos } else { 0 }
                    $self | Add-Member -NotePropertyName SxeIterPos -NotePropertyValue ($pos + 1) -Force
                    return $null
                }
                { $_ -in @('SimpleXMLElement::hasChildren','SimpleXMLIterator::hasChildren') } {
                    $items = if ($self.PSObject.Properties['SxeIterItems']) { $self.SxeIterItems } else { $null }
                    $pos = if ($self.PSObject.Properties['SxeIterPos']) { [int]$self.SxeIterPos } else { 0 }
                    if ($null -eq $items -or $pos -lt 0 -or $pos -ge $items.Count) { return $false }
                    $curNode = $items[$pos].Value
                    return ($null -ne $curNode -and $curNode.Count() -gt 0)
                }
                { $_ -in @('SimpleXMLElement::getChildren','SimpleXMLIterator::getChildren') } {
                    $items = if ($self.PSObject.Properties['SxeIterItems']) { $self.SxeIterItems } else { $null }
                    $pos = if ($self.PSObject.Properties['SxeIterPos']) { [int]$self.SxeIterPos } else { 0 }
                    if ($null -eq $items -or $pos -lt 0 -or $pos -ge $items.Count) { return $null }
                    return (New-PhpSxeObject $items[$pos].Value ([string]$self.Class))
                }
            }
            return $null
        }
        function Test-PhpSqlite3CallbackParam0ByRef($cb) {
            try {
                $def = Get-PhpValueCallableDefinition $cb
                if ($null -ne $def -and $def.Params.Count -gt 0 -and [bool]$def.Params[0].ByRef) { return $true }
            } catch {}
            return $false
        }
        function Ensure-PhpSqlite3CallbackDelegates {
            if ($null -eq [AllPhp.Sqlite3Runtime.Sqlite3Callbacks]::OnUdf) {
                [AllPhp.Sqlite3Runtime.Sqlite3Callbacks]::OnUdf = [AllPhp.Sqlite3Runtime.Sqlite3UdfDelegate]{
                    param([int]$cbId, $nativeArgs, [string[]]$errBox)
                    if ($null -ne $state -and $state.ContainsKey('Sqlite3PendingCallbackEx') -and $null -ne $state['Sqlite3PendingCallbackEx']) {
                        $errBox[0] = '__PHP_EX__'
                        return $null
                    }
                    $cbMap = if ($null -ne $state -and $state.ContainsKey('Sqlite3Callbacks')) { $state['Sqlite3Callbacks'] } else { $null }
                    if ($null -eq $cbMap -or -not $cbMap.ContainsKey($cbId)) {
                        return [AllPhp.Sqlite3Runtime.Sqlite3Val]::MakeNull()
                    }
                    $entry = $cbMap[$cbId]
                    $phpArgs = @()
                    if ($null -ne $nativeArgs) {
                        foreach ($nv in $nativeArgs) {
                            $phpArgs += ,(Convert-Sqlite3ValToPhp $nv)
                        }
                    }
                    try {
                        $savedCbCtx = $state.ClassContext
                        if ($entry.PSObject.Properties['CallerScope'] -and -not [string]::IsNullOrEmpty([string]$entry.CallerScope)) {
                            $state.ClassContext = [string]$entry.CallerScope
                        }
                        try {
                            $ret = Invoke-PhpValueCallable $entry.Fn $phpArgs 'SQLite3::createFunction' $null $true
                        } finally {
                            $state.ClassContext = $savedCbCtx
                        }
                        return (Convert-PhpToSqlite3Val $ret 0 $false)
                    } catch {
                        $th = Get-PhpThrown $_
                        if ($null -ne $th) {
                            Remove-PhpCaughtThrown $_
                            $state['Sqlite3PendingCallbackEx'] = $th
                            $msg = if ($th.PSObject.Properties['Props'] -and $th.Props.ContainsKey('message')) { Get-PhpHostText $th.Props['message'] } else { 'Exception in callback' }
                            $errBox[0] = $msg
                        } else {
                            $errBox[0] = [string]$_.Exception.Message
                        }
                        return $null
                    }
                }
            }
            if ($null -eq [AllPhp.Sqlite3Runtime.Sqlite3Callbacks]::OnAggStep) {
                [AllPhp.Sqlite3Runtime.Sqlite3Callbacks]::OnAggStep = [AllPhp.Sqlite3Runtime.Sqlite3AggStepDelegate]{
                    param([int]$cbId, [long]$ctxKey, [int]$rowNum, $nativeArgs, [string[]]$errBox)
                    if ($null -ne $state -and $state.ContainsKey('Sqlite3PendingCallbackEx') -and $null -ne $state['Sqlite3PendingCallbackEx']) {
                        $errBox[0] = '__PHP_EX__'
                        return
                    }
                    $cbMap = if ($null -ne $state -and $state.ContainsKey('Sqlite3Callbacks')) { $state['Sqlite3Callbacks'] } else { $null }
                    if ($null -eq $cbMap -or -not $cbMap.ContainsKey($cbId)) { return }
                    $entry = $cbMap[$cbId]
                    if (-not $state.ContainsKey('Sqlite3AggCtxs') -or $null -eq $state['Sqlite3AggCtxs']) {
                        $state['Sqlite3AggCtxs'] = @{}
                    }
                    $aggMap = $state['Sqlite3AggCtxs']
                    if (-not $aggMap.ContainsKey($ctxKey)) {
                        $aggMap[$ctxKey] = [pscustomobject]@{ PhpType = 'refcell'; Value = $null }
                    }
                    $ctxCell = $aggMap[$ctxKey]
                    $byRef0 = Test-PhpSqlite3CallbackParam0ByRef $entry.StepFn
                    $phpArgs = [System.Collections.Generic.List[object]]::new()
                    [void]$phpArgs.Add($(if ($byRef0) { $ctxCell } else { $ctxCell.Value }))
                    [void]$phpArgs.Add([long]$rowNum)
                    if ($null -ne $nativeArgs) {
                        foreach ($nv in $nativeArgs) {
                            [void]$phpArgs.Add((Convert-Sqlite3ValToPhp $nv))
                        }
                    }
                    try {
                        $stepRet = Invoke-PhpValueCallable $entry.StepFn $phpArgs.ToArray() 'SQLite3::createAggregate' $null $true
                        if (-not $byRef0) { $ctxCell.Value = $stepRet }
                    } catch {
                        $th = Get-PhpThrown $_
                        if ($null -ne $th) {
                            Remove-PhpCaughtThrown $_
                            $state['Sqlite3PendingCallbackEx'] = $th
                            $msg = if ($th.PSObject.Properties['Props'] -and $th.Props.ContainsKey('message')) { Get-PhpHostText $th.Props['message'] } else { 'Exception in callback' }
                            $errBox[0] = $msg
                        } else {
                            $errBox[0] = [string]$_.Exception.Message
                        }
                    }
                }
            }
            if ($null -eq [AllPhp.Sqlite3Runtime.Sqlite3Callbacks]::OnAggFinal) {
                [AllPhp.Sqlite3Runtime.Sqlite3Callbacks]::OnAggFinal = [AllPhp.Sqlite3Runtime.Sqlite3AggFinalDelegate]{
                    param([int]$cbId, [long]$ctxKey, [int]$rowNum, [string[]]$errBox)
                    if ($null -ne $state -and $state.ContainsKey('Sqlite3PendingCallbackEx') -and $null -ne $state['Sqlite3PendingCallbackEx']) {
                        $errBox[0] = '__PHP_EX__'
                        return $null
                    }
                    $cbMap = if ($null -ne $state -and $state.ContainsKey('Sqlite3Callbacks')) { $state['Sqlite3Callbacks'] } else { $null }
                    if ($null -eq $cbMap -or -not $cbMap.ContainsKey($cbId)) {
                        return [AllPhp.Sqlite3Runtime.Sqlite3Val]::MakeNull()
                    }
                    $entry = $cbMap[$cbId]
                    $aggMap = if ($state.ContainsKey('Sqlite3AggCtxs')) { $state['Sqlite3AggCtxs'] } else { $null }
                    $ctxCell = if ($null -ne $aggMap -and $ctxKey -ne 0 -and $aggMap.ContainsKey($ctxKey)) {
                        $aggMap[$ctxKey]
                    } else {
                        [pscustomobject]@{ PhpType = 'refcell'; Value = $null }
                    }
                    $byRef0 = Test-PhpSqlite3CallbackParam0ByRef $entry.FinalFn
                    $ctxArg = if ($byRef0) { $ctxCell } else { $ctxCell.Value }
                    try {
                        $ret = Invoke-PhpValueCallable $entry.FinalFn @($ctxArg, [long]$rowNum) 'SQLite3::createAggregate' $null $true
                        return (Convert-PhpToSqlite3Val $ret 0 $false)
                    } catch {
                        $th = Get-PhpThrown $_
                        if ($null -ne $th) {
                            Remove-PhpCaughtThrown $_
                            $state['Sqlite3PendingCallbackEx'] = $th
                            $msg = if ($th.PSObject.Properties['Props'] -and $th.Props.ContainsKey('message')) { Get-PhpHostText $th.Props['message'] } else { 'Exception in callback' }
                            $errBox[0] = $msg
                        } else {
                            $errBox[0] = [string]$_.Exception.Message
                        }
                        return $null
                    } finally {
                        if ($null -ne $aggMap -and $ctxKey -ne 0 -and $aggMap.ContainsKey($ctxKey)) {
                            $aggMap.Remove($ctxKey)
                        }
                    }
                }
            }
            if ($null -eq [AllPhp.Sqlite3Runtime.Sqlite3Callbacks]::OnCollation) {
                [AllPhp.Sqlite3Runtime.Sqlite3Callbacks]::OnCollation = [AllPhp.Sqlite3Runtime.Sqlite3CollationDelegate]{
                    param([int]$cbId, [byte[]]$a, [byte[]]$b)
                    if ($null -ne $state -and $state.ContainsKey('Sqlite3PendingCallbackEx') -and $null -ne $state['Sqlite3PendingCallbackEx']) {
                        return 0
                    }
                    $cbMap = if ($null -ne $state -and $state.ContainsKey('Sqlite3Callbacks')) { $state['Sqlite3Callbacks'] } else { $null }
                    if ($null -eq $cbMap -or -not $cbMap.ContainsKey($cbId)) { return 0 }
                    $entry = $cbMap[$cbId]
                    $pa = [AllPhp.ByteValues.PhpBytes]::FromBytes($a)
                    $pb = [AllPhp.ByteValues.PhpBytes]::FromBytes($b)
                    try {
                        $cbCaller = if ($entry.Kind -ceq 'pdo_collation') { 'PDO::query' } else { 'SQLite3::createCollation' }
                        $ret = Invoke-PhpValueCallable $entry.Fn @($pa, $pb) $cbCaller $null $true
                        if ($entry.Kind -ceq 'pdo_collation' -and -not ($ret -is [int] -or $ret -is [long])) {
                            $gotT = Get-PhpBuiltinTypeName $ret
                            Throw-PhpError 'TypeError' ('PDO::query(): Return value of the collation callback must be of type int, ' + $gotT + ' returned')
                        }
                        $iv = [long](Convert-PhpCast $ret 'int')
                        if ($iv -lt 0) { return -1 }
                        if ($iv -gt 0) { return 1 }
                        return 0
                    } catch {
                        $th = Get-PhpThrown $_
                        if ($null -ne $th) {
                            Remove-PhpCaughtThrown $_
                            $state['Sqlite3PendingCallbackEx'] = $th
                        }
                        return 0
                    }
                }
            }
            if ($null -eq [AllPhp.Sqlite3Runtime.Sqlite3Callbacks]::OnAuthorizer) {
                [AllPhp.Sqlite3Runtime.Sqlite3Callbacks]::OnAuthorizer = [AllPhp.Sqlite3Runtime.Sqlite3AuthorizerDelegate]{
                    param([int]$cbId, [int]$action, [byte[]]$a1, [byte[]]$a2, [byte[]]$dbName, [byte[]]$trigName, [string[]]$errBox)
                    if ($null -ne $state -and $state.ContainsKey('Sqlite3PendingCallbackEx') -and $null -ne $state['Sqlite3PendingCallbackEx']) {
                        $errBox[0] = '__PHP_EX__'
                        return 1
                    }
                    $obVal = if ($null -ne $state -and $state.Ini.ContainsKey('open_basedir')) { [string]$state.Ini['open_basedir'] } else { '' }
                    if (-not [string]::IsNullOrEmpty($obVal) -and $action -eq 24) {
                        if ($null -eq $a1) { return 1 }
                        $rawAtt = [System.Text.Encoding]::UTF8.GetString($a1)
                        if ($rawAtt -cne ':memory:' -and -not [string]::IsNullOrEmpty($rawAtt)) {
                            $attPath = $rawAtt
                            if ($attPath.StartsWith('file:', [System.StringComparison]::OrdinalIgnoreCase)) {
                                $attPath = $attPath.Substring(5)
                                if ($attPath.StartsWith('//localhost/', [System.StringComparison]::OrdinalIgnoreCase)) {
                                    $attPath = $attPath.Substring(11)
                                } elseif ($attPath.StartsWith('//', [System.StringComparison]::Ordinal)) {
                                    $attPath = $attPath.Substring(2)
                                }
                                $qIdx = $attPath.IndexOfAny(@('?', '#'))
                                if ($qIdx -ge 0) { $attPath = $attPath.Substring(0, $qIdx) }
                                try { $attPath = [System.Uri]::UnescapeDataString($attPath) } catch {}
                            }
                            $resolvedAtt = Resolve-PhpFilesystemPath $attPath $false
                            if (-not (Test-PhpOpenBasedir $resolvedAtt 'SQLite3::query' $false)) {
                                return 1
                            }
                        }
                    }
                    $cbMap = if ($null -ne $state -and $state.ContainsKey('Sqlite3Callbacks')) { $state['Sqlite3Callbacks'] } else { $null }
                    if ($null -eq $cbMap -or -not $cbMap.ContainsKey($cbId)) { return 0 }
                    $entry = $cbMap[$cbId]
                    if ($null -eq $entry.Fn) { return 0 }
                    $p1 = if ($null -eq $a1) { $null } else { [AllPhp.ByteValues.PhpBytes]::FromBytes($a1) }
                    $p2 = if ($null -eq $a2) { $null } else { [AllPhp.ByteValues.PhpBytes]::FromBytes($a2) }
                    $p3 = if ($null -eq $dbName) { $null } else { [AllPhp.ByteValues.PhpBytes]::FromBytes($dbName) }
                    $p4 = if ($null -eq $trigName) { $null } else { [AllPhp.ByteValues.PhpBytes]::FromBytes($trigName) }
                    try {
                        $ret = Invoke-PhpValueCallable $entry.Fn @([long]$action, $p1, $p2, $p3, $p4) 'SQLite3::setAuthorizer' $null $true
                        if (-not ($ret -is [int] -or $ret -is [long])) {
                            try { Throw-PhpError 'ValueError' 'The authorizer callback returned an invalid type: expected int' } catch {
                                $th = Get-PhpThrown $_
                                if ($null -ne $th) { Remove-PhpCaughtThrown $_; $state['Sqlite3PendingCallbackEx'] = $th; $state['Sqlite3PendingAuthChain'] = $true }
                            }
                            $errBox[0] = '__AUTH_INVALID__'
                            return 1
                        }
                        $iv = [long]$ret
                        if ($iv -notin @(0, 1, 2)) {
                            try { Throw-PhpError 'ValueError' ('The authorizer callback returned an invalid value: ' + [string]$iv) } catch {
                                $th = Get-PhpThrown $_
                                if ($null -ne $th) { Remove-PhpCaughtThrown $_; $state['Sqlite3PendingCallbackEx'] = $th; $state['Sqlite3PendingAuthChain'] = $true }
                            }
                            $errBox[0] = '__AUTH_INVALID__'
                            return 1
                        }
                        return [int]$iv
                    } catch {
                        $th = Get-PhpThrown $_
                        if ($null -ne $th) {
                            Remove-PhpCaughtThrown $_
                            $state['Sqlite3PendingCallbackEx'] = $th
                            $errBox[0] = '__PHP_EX__'
                        } else {
                            $errBox[0] = [string]$_.Exception.Message
                        }
                        return 1
                    }
                }
            }
        }
        function Convert-Sqlite3ValToPhp($sv) {
            if ($null -eq $sv -or $sv.Kind -eq [AllPhp.Sqlite3Runtime.Sqlite3ValKind]::Null) { return $null }
            if ($sv.Kind -eq [AllPhp.Sqlite3Runtime.Sqlite3ValKind]::Int64) { return [long]$sv.IntVal }
            if ($sv.Kind -eq [AllPhp.Sqlite3Runtime.Sqlite3ValKind]::Double) { return [double]$sv.DoubleVal }
            return [AllPhp.ByteValues.PhpBytes]::FromBytes($sv.BytesVal)
        }
        function Convert-PhpToSqlite3Bytes($val) {
            if ($null -ne $val -and $val.PSObject.Properties['IsPhpResource'] -and [bool]$val.IsPhpResource) {
                if ($val.PSObject.Properties['StreamKind'] -and ($val.StreamKind -ceq 'sqlite3_blob' -or $val.StreamKind -ceq 'zlib' -or $val.StreamKind -ceq 'bz2' -or $val.StreamKind -ceq 'zip' -or $val.StreamKind -ceq 'memory')) {
                    $sRes = Invoke-PhpFunction 'stream_get_contents' @($val)
                    if ($sRes -is [AllPhp.ByteValues.PhpBytes]) { return ,($sRes.ToArray()) }
                    if ($sRes -is [string]) { return ,([AllPhp.ByteValues.PhpBytes]::FromUtf8($sRes).ToArray()) }
                    return ,([byte[]]::new(0))
                }
                $ms = [System.IO.MemoryStream]::new()
                try {
                    while ($true) {
                        $chunk = Invoke-PhpFunction 'fread' @($val, [long]8192)
                        if ($chunk -is [AllPhp.ByteValues.PhpBytes]) {
                            $ca = $chunk.ToArray()
                            if ($ca.Length -eq 0) { break }
                            $ms.Write($ca, 0, $ca.Length)
                        } elseif ($chunk -is [string] -and $chunk.Length -gt 0) {
                            $ca = [AllPhp.ByteValues.PhpBytes]::FromUtf8($chunk).ToArray()
                            $ms.Write($ca, 0, $ca.Length)
                        } else {
                            break
                        }
                    }
                    return ,($ms.ToArray())
                } finally {
                    $ms.Dispose()
                }
            }
            if ($val -is [AllPhp.ByteValues.PhpBytes]) { return ,($val.ToArray()) }
            $strObj = Convert-PhpCast $val 'string'
            if ($strObj -is [AllPhp.ByteValues.PhpBytes]) { return ,($strObj.ToArray()) }
            return ,([AllPhp.ByteValues.PhpBytes]::FromUtf8([string]$strObj).ToArray())
        }
        function Convert-PhpToSqlite3Val($val, [int]$type, [bool]$explicitType) {
            if (Is-PhpRefCell $val) { $val = $val.Value }
            if ($explicitType) {
                if ($type -eq 5) { return [AllPhp.Sqlite3Runtime.Sqlite3Val]::MakeNull() }
                if ($type -eq 1) {
                    if ($null -eq $val) { return [AllPhp.Sqlite3Runtime.Sqlite3Val]::MakeInt([long]0) }
                    return [AllPhp.Sqlite3Runtime.Sqlite3Val]::MakeInt([long](Convert-PhpCast $val 'int'))
                }
                if ($type -eq 2) {
                    return [AllPhp.Sqlite3Runtime.Sqlite3Val]::MakeDouble([double](Convert-PhpCast $val 'float'))
                }
                if ($type -eq 4) {
                    if ($null -eq $val) { return [AllPhp.Sqlite3Runtime.Sqlite3Val]::MakeNull() }
                    return [AllPhp.Sqlite3Runtime.Sqlite3Val]::MakeBlob((Convert-PhpToSqlite3Bytes $val))
                }
                if ($null -eq $val) { return [AllPhp.Sqlite3Runtime.Sqlite3Val]::MakeNull() }
                return [AllPhp.Sqlite3Runtime.Sqlite3Val]::MakeText((Convert-PhpToSqlite3Bytes $val))
            }
            if ($null -eq $val) { return [AllPhp.Sqlite3Runtime.Sqlite3Val]::MakeNull() }
            if ($val -is [bool]) {
                $bv = if ($val) { [long]1 } else { [long]0 }
                return [AllPhp.Sqlite3Runtime.Sqlite3Val]::MakeInt($bv)
            }
            if ($val -is [int] -or $val -is [long]) { return [AllPhp.Sqlite3Runtime.Sqlite3Val]::MakeInt([long]$val) }
            if ($val -is [double] -or $val -is [float] -or $val -is [decimal]) { return [AllPhp.Sqlite3Runtime.Sqlite3Val]::MakeDouble([double]$val) }
            return [AllPhp.Sqlite3Runtime.Sqlite3Val]::MakeText((Convert-PhpToSqlite3Bytes $val))
        }
        function Throw-PhpPendingSqlite3CallbackException {
            if ($null -ne $state -and $state.ContainsKey('Sqlite3PendingCallbackEx') -and $null -ne $state['Sqlite3PendingCallbackEx']) {
                if ($state.ContainsKey('Sqlite3PendingAuthChain') -and [bool]$state['Sqlite3PendingAuthChain']) {
                    return
                }
                $ex = $state['Sqlite3PendingCallbackEx']
                $state['Sqlite3PendingCallbackEx'] = $null
                Throw-PhpObject $ex
            }
        }
        function Invoke-PhpSqlite3Failure($db, [string]$opName, [string]$msg, [long]$code = 0) {
            if ($null -ne $state -and $state.ContainsKey('Sqlite3PendingCallbackEx') -and $null -ne $state['Sqlite3PendingCallbackEx']) {
                $prevEx = $state['Sqlite3PendingCallbackEx']
                $isChain = ($state.ContainsKey('Sqlite3PendingAuthChain') -and [bool]$state['Sqlite3PendingAuthChain'])
                $state['Sqlite3PendingCallbackEx'] = $null
                $state['Sqlite3PendingAuthChain'] = $false
                if ($isChain) {
                    try { Throw-PhpError 'SQLite3Exception' $msg '' $code } catch {
                        $outerEx = Get-PhpThrown $_
                        if ($null -ne $outerEx) { Link-PhpExceptionPrevious $outerEx $prevEx }
                        throw
                    }
                }
                Throw-PhpObject $prevEx
            }
            if ($null -ne $db -and [bool]$db.EnableExceptions) {
                Throw-PhpError 'SQLite3Exception' $msg '' $code
            }
            Write-PhpDiagnostic 2 ($opName + '(): ' + $msg)
            return $false
        }
        function New-PhpSqlite3StmtObj($st) {
            return [pscustomobject]@{
                PhpType = 'object'; Id = (New-PhpObjectId); Class = 'SQLite3Stmt'
                Props = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                Sqlite3Stmt = $st
                Sqlite3BoundParams = @{}
            }
        }
        function New-PhpSqlite3ResultObj($sr) {
            return [pscustomobject]@{
                PhpType = 'object'; Id = (New-PhpObjectId); Class = 'SQLite3Result'
                Props = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                Sqlite3Result = $sr
            }
        }
        function Resolve-PhpSqlite3ParamIndex($st, $paramVal, [string]$methodName) {
            if ($paramVal -is [int] -or $paramVal -is [long]) {
                return [int]$paramVal
            }
            $pTxt = Get-PhpHostText $paramVal
            if ($pTxt -cmatch '^[0-9]+$') {
                $n = [long]0
                if ([long]::TryParse($pTxt, [ref]$n) -and $n -le [int]::MaxValue) { return [int]$n }
            }
            [bool]$inv = $false
            return $st.FindParamIndex($pTxt, [ref]$inv)
        }
        function Sync-PhpSqlite3StmtBoundParams($self, $st) {
            if (-not $self.PSObject.Properties['Sqlite3BoundParams'] -or $null -eq $self.Sqlite3BoundParams) { return }
            foreach ($k in @($self.Sqlite3BoundParams.Keys)) {
                $bp = $self.Sqlite3BoundParams[$k]
                $v = if ($null -ne $bp.RefCell) { $bp.RefCell.Value } else { $bp.ValueSnapshot }
                $exp = if ($bp.PSObject.Properties['ExplicitType']) { [bool]$bp.ExplicitType } else { $true }
                $sv = Convert-PhpToSqlite3Val $v ([int]$bp.Type) $exp
                [void]$st.BindVal([int]$k, $sv)
            }
        }
        function Build-PhpSqlite3RowArray($row, [int]$mode) {
            $arr = New-PhpArray
            $nCols = if ($null -ne $row.Values) { $row.Values.Count } else { 0 }
            for ($i = 0; $i -lt $nCols; $i++) {
                $pv = Convert-Sqlite3ValToPhp $row.Values[$i]
                if (($mode -band 2) -ne 0) {
                    Set-PhpArrayItem $arr ([long]$i) $pv $false
                }
                if (($mode -band 1) -ne 0) {
                    $colName = if ($null -ne $row.ColNames -and $i -lt $row.ColNames.Length) { [string]$row.ColNames[$i] } else { [string]$i }
                    Set-PhpArrayItem $arr $colName $pv $false
                }
            }
            return $arr
        }
        function Invoke-PhpSqlite3Op([string]$op, $evalArgs) {
            switch ($op) {
                'SQLite3::version' {
                    $arr = New-PhpArray
                    Set-PhpArrayItem $arr 'versionString' ([AllPhp.ByteValues.PhpBytes]::FromUtf8([AllPhp.Sqlite3Runtime.Sqlite3Db]::LibVersion())) $false
                    Set-PhpArrayItem $arr 'versionNumber' ([long][AllPhp.Sqlite3Runtime.Sqlite3Db]::LibVersionNumber()) $false
                    return $arr
                }
                'SQLite3::escapeString' {
                    $rawBytes = Convert-PhpToSqlite3Bytes $evalArgs[1]
                    $cnt = 0
                    foreach ($b in $rawBytes) { if ($b -eq 0x27) { $cnt++ } }
                    if ($cnt -eq 0) { return [AllPhp.ByteValues.PhpBytes]::FromBytes($rawBytes) }
                    $outB = [byte[]]::new($rawBytes.Length + $cnt)
                    $j = 0
                    foreach ($b in $rawBytes) {
                        $outB[$j++] = $b
                        if ($b -eq 0x27) { $outB[$j++] = 0x27 }
                    }
                    return [AllPhp.ByteValues.PhpBytes]::FromBytes($outB)
                }
            }
            $self = $evalArgs[1]
            if ($op -in @('SQLite3::__construct','SQLite3::open')) {
                $rawFile = Get-PhpHostText $evalArgs[2]
                $flags = if ($evalArgs.Count -ge 4 -and $null -ne $evalArgs[3]) { [int](Convert-PhpCast $evalArgs[3] 'int') } else { 6 }
                $oldDb = if ($self.PSObject.Properties['Sqlite3Db']) { $self.Sqlite3Db } else { $null }
                if ($op -ceq 'SQLite3::open' -and $null -ne $oldDb -and -not $oldDb.Closed) {
                    Throw-PhpError 'Exception' 'Already initialised DB Object'
                }
                if ($null -ne $oldDb -and -not $oldDb.Closed) {
                    $ek = ''; $em = ''
                    [void]$oldDb.Close([ref]$ek, [ref]$em)
                }
                $openTarget = $rawFile
                if (-not [string]::IsNullOrEmpty($rawFile) -and $rawFile -cne ':memory:' -and -not $rawFile.StartsWith('file:', [System.StringComparison]::OrdinalIgnoreCase)) {
                    $openTarget = Resolve-PhpFilesystemPath $rawFile $false
                    if (-not (Test-PhpOpenBasedir $openTarget $op $true)) {
                        Throw-PhpError 'Exception' ('open_basedir prohibits opening ' + $rawFile)
                    }
                }
                $defensive = $false
                if ($state.Ini.ContainsKey('sqlite3.defensive')) {
                    $dv = ([string]$state.Ini['sqlite3.defensive']).Trim()
                    $defensive = ($dv -iin @('1','true','on','yes') -or ($dv -cmatch '^\d+$' -and [int]$dv -ne 0))
                }
                $openRes = [AllPhp.Sqlite3Runtime.Sqlite3Db]::Open($openTarget, $flags, $defensive)
                if (-not $openRes.Ok) {
                    Throw-PhpError 'SQLite3Exception' ([string]$openRes.ErrorMessage) '' ([long]$openRes.ErrorCode)
                }
                $newDb = [AllPhp.Sqlite3Runtime.Sqlite3Db]::TakeLastOpenedDb()
                $self | Add-Member -NotePropertyName Sqlite3Db -NotePropertyValue $newDb -Force
                [void](Register-PhpOpenResource ([pscustomobject]@{ StreamKind = 'sqlite3_db'; Sqlite3Db = $newDb; IsPhpResource = $false; IsClosed = $false }))
                if ($state.Ini.ContainsKey('open_basedir') -and -not [string]::IsNullOrEmpty([string]$state.Ini['open_basedir'])) {
                    Ensure-PhpSqlite3CallbackDelegates
                    [int]$obAuthId = 0
                    if ($newDb.SetAuthorizer($true, [ref]$obAuthId) -eq 0) {
                        if (-not $state.ContainsKey('Sqlite3Callbacks') -or $null -eq $state['Sqlite3Callbacks']) { $state['Sqlite3Callbacks'] = @{} }
                        $state['Sqlite3Callbacks'][$obAuthId] = [pscustomobject]@{ Kind = 'auth'; Fn = $null }
                    }
                }
                return $null
            }
            if ($op.StartsWith('SQLite3::', [System.StringComparison]::Ordinal)) {
                $db = if ($self.PSObject.Properties['Sqlite3Db']) { $self.Sqlite3Db } else { $null }
                if ($null -eq $db) {
                    Throw-PhpError 'Error' 'The SQLite3 object has not been correctly initialised or is already closed'
                }
                if ($op -ceq 'SQLite3::enableExceptions') {
                    $en = if ($evalArgs.Count -ge 3) { [bool](Convert-PhpCast $evalArgs[2] 'bool') } else { $false }
                    if (-not $en) {
                        Write-PhpDiagnostic 8192 'SQLite3::enableExceptions(): Use of warnings for SQLite3 is deprecated'
                    }
                    $prev = [bool]$db.EnableExceptions
                    $db.EnableExceptions = $en
                    return $prev
                }
                if ($op -ceq 'SQLite3::close') {
                    $ek = ''; $em = ''
                    $ok = $db.Close([ref]$ek, [ref]$em)
                    if (-not $ok) {
                        if ($ek -ceq 'error') { Throw-PhpError 'Error' $em }
                        return (Invoke-PhpSqlite3Failure $db 'SQLite3::close' $em)
                    }
                    return $true
                }
                if ($op -ceq 'SQLite3::lastErrorCode') { return [long]$db.LastErrorCode() }
                if ($op -ceq 'SQLite3::lastExtendedErrorCode') { return [long]$db.LastExtendedErrorCode() }
                if ($op -ceq 'SQLite3::lastErrorMsg') { return [AllPhp.ByteValues.PhpBytes]::FromUtf8([string]$db.LastErrorMsg()) }
                if ($db.Closed) {
                    Throw-PhpError 'Error' 'The SQLite3 object has not been correctly initialised or is already closed'
                }
                switch ($op) {
                    'SQLite3::lastInsertRowID' { return [long]$db.LastInsertRowID() }
                    'SQLite3::lastErrorCode' { return [long]$db.LastErrorCode() }
                    'SQLite3::lastExtendedErrorCode' { return [long]$db.LastExtendedErrorCode() }
                    'SQLite3::lastErrorMsg' { return [AllPhp.ByteValues.PhpBytes]::FromUtf8([string]$db.LastErrorMsg()) }
                    'SQLite3::changes' { return [long]$db.Changes() }
                    'SQLite3::busyTimeout' { return [bool]$db.BusyTimeout([int](Convert-PhpCast $evalArgs[2] 'int')) }
                    'SQLite3::enableExtendedResultCodes' {
                        $en = if ($evalArgs.Count -ge 3) { [bool](Convert-PhpCast $evalArgs[2] 'bool') } else { $true }
                        return [bool]$db.EnableExtendedResultCodes($en)
                    }
                    'SQLite3::exec' {
                        $sqlBytes = Convert-PhpToSqlite3Bytes $evalArgs[2]
                        $r = $db.Exec($sqlBytes)
                        Throw-PhpPendingSqlite3CallbackException
                        if (-not $r.Ok) { return (Invoke-PhpSqlite3Failure $db 'SQLite3::exec' ([string]$r.ErrorMessage) ([long]$r.ErrorCode)) }
                        return $true
                    }
                    'SQLite3::prepare' {
                        $sqlBytes = Convert-PhpToSqlite3Bytes $evalArgs[2]
                        $r = $db.Prepare($sqlBytes, $false)
                        Throw-PhpPendingSqlite3CallbackException
                        if (-not $r.Ok) {
                            if ($r.ErrorCode -eq 0 -and [string]::IsNullOrEmpty([string]$r.ErrorMessage)) { return $false }
                            return (Invoke-PhpSqlite3Failure $db 'SQLite3::prepare' ([string]$r.ErrorMessage) ([long]$r.ErrorCode))
                        }
                        return (New-PhpSqlite3StmtObj $r.Stmt)
                    }
                    'SQLite3::query' {
                        $sqlBytes = Convert-PhpToSqlite3Bytes $evalArgs[2]
                        $r = $db.Query($sqlBytes)
                        Throw-PhpPendingSqlite3CallbackException
                        if (-not $r.Ok) {
                            return (Invoke-PhpSqlite3Failure $db 'SQLite3::query' ([string]$r.ErrorMessage) ([long]$r.ErrorCode))
                        }
                        return (New-PhpSqlite3ResultObj $r.Result)
                    }
                    'SQLite3::querySingle' {
                        $sqlBytes = Convert-PhpToSqlite3Bytes $evalArgs[2]
                        $entireRow = if ($evalArgs.Count -ge 4) { [bool](Convert-PhpCast $evalArgs[3] 'bool') } else { $false }
                        $r = $db.Query($sqlBytes)
                        Throw-PhpPendingSqlite3CallbackException
                        if (-not $r.Ok) { return (Invoke-PhpSqlite3Failure $db 'SQLite3::querySingle' ([string]$r.ErrorMessage) ([long]$r.ErrorCode)) }
                        $sr = $r.Result
                        $row = $sr.FetchRow()
                        [void]$sr.FinalizeResult()
                        Throw-PhpPendingSqlite3CallbackException
                        if ($row.IsError) { return (Invoke-PhpSqlite3Failure $db 'SQLite3::querySingle' ([string]$row.ErrorMessage) ([long]$row.ErrorCode)) }
                        if (-not $row.HasRow) {
                            if ($entireRow) { return (New-PhpArray) }
                            return $null
                        }
                        if ($entireRow) {
                            return (Build-PhpSqlite3RowArray $row 1)
                        }
                        if ($null -ne $row.Values -and $row.Values.Count -gt 0) {
                            return (Convert-Sqlite3ValToPhp $row.Values[0])
                        }
                        return $null
                    }
                    'SQLite3::createFunction' {
                        Ensure-PhpSqlite3CallbackDelegates
                        $fnName = Get-PhpHostText $evalArgs[2]
                        if ([string]::IsNullOrEmpty($fnName)) { return $false }
                        $cb = $evalArgs[3]
                        $argCnt = if ($evalArgs.Count -ge 5 -and $null -ne $evalArgs[4]) { [int](Convert-PhpCast $evalArgs[4] 'int') } else { -1 }
                        $fl = if ($evalArgs.Count -ge 6 -and $null -ne $evalArgs[5]) { [int](Convert-PhpCast $evalArgs[5] 'int') } else { 0 }
                        [int]$cbId = 0
                        $rc = $db.CreateFunction($fnName, $argCnt, $fl, [ref]$cbId)
                        if ($rc -ne 0) { return $false }
                        if (-not $state.ContainsKey('Sqlite3Callbacks') -or $null -eq $state['Sqlite3Callbacks']) { $state['Sqlite3Callbacks'] = @{} }
                        $state['Sqlite3Callbacks'][$cbId] = [pscustomobject]@{ Kind = 'udf'; Fn = $cb }
                        return $true
                    }
                    'SQLite3::createAggregate' {
                        Ensure-PhpSqlite3CallbackDelegates
                        $fnName = Get-PhpHostText $evalArgs[2]
                        if ([string]::IsNullOrEmpty($fnName)) { return $false }
                        $stepCb = $evalArgs[3]
                        $finalCb = $evalArgs[4]
                        $argCnt = if ($evalArgs.Count -ge 6 -and $null -ne $evalArgs[5]) { [int](Convert-PhpCast $evalArgs[5] 'int') } else { -1 }
                        [int]$cbId = 0
                        $rc = $db.CreateAggregate($fnName, $argCnt, [ref]$cbId)
                        if ($rc -ne 0) { return $false }
                        if (-not $state.ContainsKey('Sqlite3Callbacks') -or $null -eq $state['Sqlite3Callbacks']) { $state['Sqlite3Callbacks'] = @{} }
                        $state['Sqlite3Callbacks'][$cbId] = [pscustomobject]@{ Kind = 'agg'; StepFn = $stepCb; FinalFn = $finalCb }
                        return $true
                    }
                    'SQLite3::createCollation' {
                        Ensure-PhpSqlite3CallbackDelegates
                        $colName = Get-PhpHostText $evalArgs[2]
                        if ([string]::IsNullOrEmpty($colName)) { return $false }
                        $cb = $evalArgs[3]
                        [int]$cbId = 0
                        $rc = $db.CreateCollation($colName, [ref]$cbId)
                        if ($rc -ne 0) { return $false }
                        if (-not $state.ContainsKey('Sqlite3Callbacks') -or $null -eq $state['Sqlite3Callbacks']) { $state['Sqlite3Callbacks'] = @{} }
                        $state['Sqlite3Callbacks'][$cbId] = [pscustomobject]@{ Kind = 'collation'; Fn = $cb }
                        return $true
                    }
                    'SQLite3::setAuthorizer' {
                        Ensure-PhpSqlite3CallbackDelegates
                        $cb = $evalArgs[2]
                        [int]$cbId = 0
                        $obActive = ($state.Ini.ContainsKey('open_basedir') -and -not [string]::IsNullOrEmpty([string]$state.Ini['open_basedir']))
                        if ($null -eq $cb) {
                            if ($obActive) {
                                $rc = $db.SetAuthorizer($true, [ref]$cbId)
                                if ($rc -ne 0) { return $false }
                                if (-not $state.ContainsKey('Sqlite3Callbacks') -or $null -eq $state['Sqlite3Callbacks']) { $state['Sqlite3Callbacks'] = @{} }
                                $state['Sqlite3Callbacks'][$cbId] = [pscustomobject]@{ Kind = 'auth'; Fn = $null }
                                return $true
                            }
                            return ($db.SetAuthorizer($false, [ref]$cbId) -eq 0)
                        }
                        $rc = $db.SetAuthorizer($true, [ref]$cbId)
                        if ($rc -ne 0) { return $false }
                        if (-not $state.ContainsKey('Sqlite3Callbacks') -or $null -eq $state['Sqlite3Callbacks']) { $state['Sqlite3Callbacks'] = @{} }
                        $state['Sqlite3Callbacks'][$cbId] = [pscustomobject]@{ Kind = 'auth'; Fn = $cb }
                        return $true
                    }
                    'SQLite3::openBlob' {
                        $tbl = Get-PhpHostText $evalArgs[2]
                        $col = Get-PhpHostText $evalArgs[3]
                        $rowid = [long](Convert-PhpCast $evalArgs[4] 'int')
                        $dbName = if ($evalArgs.Count -ge 6 -and $null -ne $evalArgs[5]) { Get-PhpHostText $evalArgs[5] } else { 'main' }
                        $fl = if ($evalArgs.Count -ge 7 -and $null -ne $evalArgs[6]) { [int](Convert-PhpCast $evalArgs[6] 'int') } else { 1 }
                        $rw = (($fl -band 2) -ne 0)
                        $r = $db.OpenBlob($tbl, $col, $rowid, $dbName, $rw)
                        if (-not $r.Ok) { return (Invoke-PhpSqlite3Failure $db 'SQLite3::openBlob' ([string]$r.ErrorMessage) ([long]$r.ErrorCode)) }
                        $mText = if ($rw) { 'r+b' } else { 'rb' }
                        return (New-PhpSqlite3BlobStreamResource $r.Blob $mText)
                    }
                    'SQLite3::backup' {
                        $destObj = $evalArgs[2]
                        $destDb = if ($null -ne $destObj -and $destObj.PSObject.Properties['Sqlite3Db']) { $destObj.Sqlite3Db } else { $null }
                        if ($null -eq $destDb -or $destDb.Closed) {
                            Throw-PhpError 'Error' 'The SQLite3 object has not been correctly initialised or is already closed'
                        }
                        $srcName = if ($evalArgs.Count -ge 4 -and $null -ne $evalArgs[3]) { Get-PhpHostText $evalArgs[3] } else { 'main' }
                        $dstName = if ($evalArgs.Count -ge 5 -and $null -ne $evalArgs[4]) { Get-PhpHostText $evalArgs[4] } else { 'main' }
                        $r = $db.Backup($destDb, $srcName, $dstName)
                        if (-not $r.Ok) { return (Invoke-PhpSqlite3Failure $db 'SQLite3::backup' ([string]$r.ErrorMessage) ([long]$r.ErrorCode)) }
                        return $true
                    }
                    'SQLite3::loadExtension' {
                        $extDir = if ($state.Ini.ContainsKey('sqlite3.extension_dir')) { [string]$state.Ini['sqlite3.extension_dir'] } else { '' }
                        if ([string]::IsNullOrEmpty($extDir)) {
                            return (Invoke-PhpSqlite3Failure $db 'SQLite3::loadExtension' 'sqlite3.extension_dir is not set')
                        }
                        $libName = Get-PhpHostText $evalArgs[2]
                        $rawComb = [System.IO.Path]::Combine($extDir, $libName)
                        $libPath = Resolve-PhpFilesystemPath $rawComb $false
                        if (-not [System.IO.File]::Exists($libPath)) {
                            return (Invoke-PhpSqlite3Failure $db 'SQLite3::loadExtension' ("Unable to load extension at '" + $rawComb + "'"))
                        }
                        $r = $db.LoadExtension($libPath)
                        if (-not $r.Ok) { return (Invoke-PhpSqlite3Failure $db 'SQLite3::loadExtension' ([string]$r.ErrorMessage) ([long]$r.ErrorCode)) }
                        return $true
                    }
                }
                return $false
            }
            if ($op.StartsWith('SQLite3Stmt::', [System.StringComparison]::Ordinal)) {
                $st = if ($self.PSObject.Properties['Sqlite3Stmt']) { $self.Sqlite3Stmt } else { $null }
                if ($op -ceq 'SQLite3Stmt::close') {
                    if ($null -eq $st) { return $true }
                    return [bool]$st.Close()
                }
                if ($null -ne $st -and ($null -eq $st.Db -or $st.Db.Closed)) {
                    Throw-PhpError 'Error' 'The SQLite3 object has not been correctly initialised or is already closed'
                }
                if ($null -eq $st -or $st.Closed) {
                    Throw-PhpError 'Error' 'The SQLite3Stmt object has not been correctly initialised or is already closed'
                }
                switch ($op) {
                    'SQLite3Stmt::paramCount' { return [long]$st.ParamCount }
                    'SQLite3Stmt::readOnly' { return [bool]$st.ReadOnly() }
                    'SQLite3Stmt::busy' { return [bool]$st.Busy() }
                    'SQLite3Stmt::explain' { return [long]$st.ExplainMode() }
                    'SQLite3Stmt::reset' { return [bool]$st.Reset() }
                    'SQLite3Stmt::clear' {
                        if ($self.PSObject.Properties['Sqlite3BoundParams'] -and $null -ne $self.Sqlite3BoundParams) {
                            $self.Sqlite3BoundParams.Clear()
                        }
                        return [bool]$st.ClearBindings()
                    }
                    'SQLite3Stmt::bindParam' {
                        $idx = Resolve-PhpSqlite3ParamIndex $st $evalArgs[2] 'SQLite3Stmt::bindParam'
                        if ($idx -lt 1 -or $idx -gt $st.ParamCount) { return $false }
                        $bType = [int](Convert-PhpCast $evalArgs[3] 'int')
                        $expType = if ($evalArgs.Count -ge 6) { [bool]$evalArgs[5] } else { $true }
                        $varCell = if ($state.Vars.ContainsKey('var') -and (Is-PhpRefCell $state.Vars['var'])) { $state.Vars['var'] } else { $null }
                        if (-not $self.PSObject.Properties['Sqlite3BoundParams'] -or $null -eq $self.Sqlite3BoundParams) {
                            $self | Add-Member -NotePropertyName Sqlite3BoundParams -NotePropertyValue @{} -Force
                        }
                        $self.Sqlite3BoundParams[$idx] = [pscustomobject]@{ RefCell = $varCell; ValueSnapshot = $evalArgs[4]; Type = $bType; ExplicitType = $expType }
                        return $true
                    }
                    'SQLite3Stmt::bindValue' {
                        $idx = Resolve-PhpSqlite3ParamIndex $st $evalArgs[2] 'SQLite3Stmt::bindValue'
                        if ($idx -lt 1 -or $idx -gt $st.ParamCount) { return $false }
                        $bType = [int](Convert-PhpCast $evalArgs[4] 'int')
                        $expType = if ($evalArgs.Count -ge 6) { [bool]$evalArgs[5] } else { $true }
                        if (-not $self.PSObject.Properties['Sqlite3BoundParams'] -or $null -eq $self.Sqlite3BoundParams) {
                            $self | Add-Member -NotePropertyName Sqlite3BoundParams -NotePropertyValue @{} -Force
                        }
                        $self.Sqlite3BoundParams[$idx] = [pscustomobject]@{ RefCell = $null; ValueSnapshot = $evalArgs[3]; Type = $bType; ExplicitType = $expType }
                        return $true
                    }
                    'SQLite3Stmt::execute' {
                        [void]$st.Reset()
                        Sync-PhpSqlite3StmtBoundParams $self $st
                        $r = $st.Execute()
                        Throw-PhpPendingSqlite3CallbackException
                        if (-not $r.Ok) { return (Invoke-PhpSqlite3Failure $st.Db 'SQLite3Stmt::execute' ([string]$r.ErrorMessage) ([long]$r.ErrorCode)) }
                        return (New-PhpSqlite3ResultObj $r.Result)
                    }
                    'SQLite3Stmt::getSQL' {
                        $exp = if ($evalArgs.Count -ge 3) { [bool](Convert-PhpCast $evalArgs[2] 'bool') } else { $false }
                        if ($exp) { Sync-PhpSqlite3StmtBoundParams $self $st }
                        $sqlText = $st.GetSql($exp)
                        if ($null -eq $sqlText) { return $false }
                        return [AllPhp.ByteValues.PhpBytes]::FromUtf8([string]$sqlText)
                    }
                    { $_ -in @('SQLite3Stmt::setExplainMode','SQLite3Stmt::setExplain') } {
                        $mode = [int](Convert-PhpCast $evalArgs[2] 'int')
                        if ($mode -notin @(0, 1, 2)) {
                            $errMsg = if ($op -ceq 'SQLite3Stmt::setExplain') {
                                'SQLite3Stmt::setExplain(): Argument #1 ($mode) must be one of the SQLite3Stmt::EXPLAIN_MODE_* constants'
                            } else {
                                'SQLite3Stmt::setExplainMode(): Argument #1 ($mode) must be one of SQLite3Stmt::EXPLAIN_MODE_PREPARED, SQLite3Stmt::EXPLAIN_MODE_EXPLAIN, or SQLite3Stmt::EXPLAIN_MODE_EXPLAIN_QUERY_PLAN'
                            }
                            Throw-PhpError 'ValueError' $errMsg
                        }
                        $rc = $st.SetExplainMode($mode)
                        if ($rc -ne 0) {
                            return (Invoke-PhpSqlite3Failure $st.Db $op ([string]$st.Db.LastErrorMsg()) ([long]$rc))
                        }
                        return $true
                    }
                }
                return $false
            }
            if ($op.StartsWith('SQLite3Result::', [System.StringComparison]::Ordinal)) {
                $sr = if ($self.PSObject.Properties['Sqlite3Result']) { $self.Sqlite3Result } else { $null }
                if ($op -ceq 'SQLite3Result::finalize') {
                    if ($null -eq $sr) { return $true }
                    return [bool]$sr.FinalizeResult()
                }
                if ($null -eq $sr -or $sr.Finalized -or $null -eq $sr.Stmt -or $sr.Stmt.Closed -or $null -eq $sr.Db -or $sr.Db.Closed) {
                    Throw-PhpError 'Error' 'The SQLite3Result object has not been correctly initialised or is already closed'
                }
                switch ($op) {
                    'SQLite3Result::numColumns' { return [long]$sr.NumColumns }
                    'SQLite3Result::columnName' {
                        $col = [int](Convert-PhpCast $evalArgs[2] 'int')
                        $cn = $sr.ColumnName($col)
                        if ($null -eq $cn) { return $false }
                        return [AllPhp.ByteValues.PhpBytes]::FromUtf8([string]$cn)
                    }
                    'SQLite3Result::columnType' {
                        $col = [int](Convert-PhpCast $evalArgs[2] 'int')
                        if ($col -lt 0 -or $col -ge $sr.NumColumns) { return $false }
                        $ct = [int]$sr.ColumnType($col)
                        if ($ct -lt 0) { return $false }
                        return [long]$ct
                    }
                    'SQLite3Result::fetchArray' {
                        $mode = if ($evalArgs.Count -ge 3 -and $null -ne $evalArgs[2]) { [int](Convert-PhpCast $evalArgs[2] 'int') } else { 3 }
                        if ($mode -notin @(1, 2, 3)) {
                            Throw-PhpError 'ValueError' 'SQLite3Result::fetchArray(): Argument #1 ($mode) must be one of SQLITE3_ASSOC, SQLITE3_NUM, or SQLITE3_BOTH'
                        }
                        $row = $sr.FetchRow()
                        Throw-PhpPendingSqlite3CallbackException
                        if ($row.IsError) { return (Invoke-PhpSqlite3Failure $sr.Db 'SQLite3Result::fetchArray' ([string]$row.ErrorMessage) ([long]$row.ErrorCode)) }
                        if (-not $row.HasRow) { return $false }
                        return (Build-PhpSqlite3RowArray $row $mode)
                    }
                    'SQLite3Result::fetchAll' {
                        $mode = if ($evalArgs.Count -ge 3 -and $null -ne $evalArgs[2]) { [int](Convert-PhpCast $evalArgs[2] 'int') } else { 3 }
                        if ($mode -notin @(1, 2, 3)) {
                            Throw-PhpError 'ValueError' 'SQLite3Result::fetchAll(): Argument #1 ($mode) must be one of SQLITE3_ASSOC, SQLITE3_NUM, or SQLITE3_BOTH'
                        }
                        $outArr = New-PhpArray
                        while ($true) {
                            $row = $sr.FetchRow()
                            Throw-PhpPendingSqlite3CallbackException
                            if ($row.IsError) {
                                [void](Invoke-PhpSqlite3Failure $sr.Db 'SQLite3Result::fetchAll' ([string]$row.ErrorMessage) ([long]$row.ErrorCode))
                                break
                            }
                            if (-not $row.HasRow) { break }
                            Set-PhpArrayItem $outArr $null (Build-PhpSqlite3RowArray $row $mode) $true
                        }
                        return $outArr
                    }
                    'SQLite3Result::reset' { return [bool]$sr.Reset() }
                }
                return $false
            }
            return $false
        }
        function New-PhpPdoExceptionObject([string]$message, [string]$sqlState = 'HY000', $errorInfoArr = $null, $prevEx = $null) {
            Ensure-PhpPrelude
            $obj = [pscustomobject]@{
                PhpType = 'object'; Id = (New-PhpObjectId); Class = 'PDOException'
                Props = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                PrivateProps = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                UnsetProps = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
            }
            if (-not $state.ParsingInternalPrelude) { [void]$state.TrackedObjects.Add($obj) }
            $obj.Props['message'] = if ($null -eq $message) { [AllPhp.ByteValues.PhpBytes]::Empty } else { To-PhpBytes $message }
            $obj.Props['code'] = To-PhpBytes $sqlState
            $obj.Props['errorInfo'] = $errorInfoArr
            Set-PhpThrowablePrivateProp $obj 'string' ([AllPhp.ByteValues.PhpBytes]::Empty)
            Set-PhpThrowablePrivateProp $obj 'previous' $prevEx
            Initialize-PhpThrowable $obj
            return $obj
        }
        function New-PhpPdoErrorInfoArray([string]$sqlState, $driverCode, $driverMsg) {
            $arr = New-PhpArray
            Set-PhpArrayItem $arr ([long]0) (To-PhpBytes $sqlState) $false
            Set-PhpArrayItem $arr ([long]1) $(if ($null -eq $driverCode) { $null } else { [long]$driverCode }) $false
            Set-PhpArrayItem $arr ([long]2) $(if ($null -eq $driverMsg) { $null } else { To-PhpBytes ([string]$driverMsg) }) $false
            return $arr
        }
        function Get-PhpPdoDriverCode($pdoState, $resObj) {
            if ($null -ne $pdoState -and [bool]$pdoState.Attributes[1002]) {
                return [long]$resObj.ExtendedErrorCode
            }
            return [long]$resObj.ErrorCode
        }
        function Assert-PhpPdoCallable($cb, [string]$funcLabel, [int]$argNum, [string]$argName) {
            $callerScope = ''
            if ($null -ne $state.CallStack -and $state.CallStack.Count -ge 2) {
                for ($si = $state.CallStack.Count - 2; $si -ge 0; $si--) {
                    $fn = [string]$state.CallStack[$si].Name
                    if ([string]::IsNullOrEmpty($fn)) { continue }
                    $idxArrow = $fn.IndexOf('->')
                    $idxColon = $fn.IndexOf('::')
                    $sepIdx = if ($idxArrow -gt 0 -and ($idxColon -lt 0 -or $idxArrow -lt $idxColon)) { $idxArrow } else { $idxColon }
                    if ($sepIdx -gt 0) {
                        $ownerPart = $fn.Substring(0, $sepIdx)
                        if ($ownerPart -cne 'PDO' -and $ownerPart -cne 'Pdo\Sqlite' -and $ownerPart -cne 'PDOStatement') {
                            $callerScope = $ownerPart
                            break
                        }
                    } else {
                        break
                    }
                }
            }
            $savedCtx = $state.ClassContext
            if (-not [string]::IsNullOrEmpty($callerScope)) { $state.ClassContext = $callerScope }
            try {
                $validated = Assert-PhpValueCallable $cb 'Closure::fromCallable'
                return [pscustomobject]@{ Callable = $validated; CallerScope = $callerScope }
            } catch {
                $th = Get-PhpThrown $_
                if ($null -ne $th -and $th.PSObject.Properties['Props'] -and $th.Props.ContainsKey('message')) {
                    Remove-PhpCaughtThrown $_
                    $rawMsg = Get-PhpHostText $th.Props['message']
                    $pfx = 'Failed to create closure from callable: '
                    $reason = if ($rawMsg.StartsWith($pfx, [System.StringComparison]::Ordinal)) { $rawMsg.Substring($pfx.Length) } else { $rawMsg }
                    Throw-PhpError 'TypeError' ($funcLabel + '(): Argument #' + $argNum + ' ($' + $argName + ') must be a valid callback, ' + $reason)
                }
                throw
            } finally {
                $state.ClassContext = $savedCtx
            }
        }
        function Resolve-PhpPdoStatementClassSpec($val, [string]$callerName, [string]$argDesc) {
            if (-not (Is-PhpArray $val)) {
                Throw-PhpError 'TypeError' ($callerName + '(): ' + $argDesc + ' PDO::ATTR_STATEMENT_CLASS value must be of type array, ' + (Get-PhpBuiltinTypeName $val) + ' given')
            }
            if ($val.Items.Count -lt 1) {
                Throw-PhpError 'TypeError' ($callerName + '(): ' + $argDesc + ' PDO::ATTR_STATEMENT_CLASS class must be a valid class')
            }
            $items = @($val.Items.Values)
            if (-not (Is-PhpStringValue $items[0])) {
                Throw-PhpError 'TypeError' ($callerName + '(): ' + $argDesc + ' PDO::ATTR_STATEMENT_CLASS class must be a valid class')
            }
            $cls = (Get-PhpHostText $items[0]).TrimStart('\')
            $resolvedStmtCls = if ([string]::IsNullOrEmpty($cls)) { '' } else { Resolve-PhpClass $cls }
            if (-not [string]::IsNullOrEmpty($resolvedStmtCls) -and -not $state.Classes.ContainsKey($resolvedStmtCls)) {
                [void](Invoke-PhpAutoload $resolvedStmtCls)
                $resolvedStmtCls = Resolve-PhpClass $cls
            }
            if ([string]::IsNullOrEmpty($resolvedStmtCls) -or -not $state.Classes.ContainsKey($resolvedStmtCls)) {
                Throw-PhpError 'TypeError' ($callerName + '(): ' + $argDesc + ' PDO::ATTR_STATEMENT_CLASS class must be a valid class')
            }
            if (-not (Test-PhpInstanceOf $resolvedStmtCls 'PDOStatement') -and $resolvedStmtCls -cne 'PDOStatement') {
                Throw-PhpError 'TypeError' ($callerName + '(): ' + $argDesc + ' PDO::ATTR_STATEMENT_CLASS class must be derived from PDOStatement')
            }
            $canonCls = [string]$state.Classes[$resolvedStmtCls].Name
            if ($canonCls -cne 'PDOStatement') {
                $ctorM = Find-OptionalPhpMethod $canonCls '__construct'
                if ($null -ne $ctorM -and $ctorM.Owner -cne 'PDOStatement' -and [string]$ctorM.Visibility -ceq 'public') {
                    Throw-PhpError 'TypeError' ($callerName + '(): ' + $argDesc + ' User-supplied statement class cannot have a public constructor')
                }
            }
            $cArgs = @()
            $cArgsArr = $null
            if ($items.Count -ge 2 -and $null -ne $items[1]) {
                if (-not (Is-PhpArray $items[1])) {
                    if ($callerName -ceq 'PDO::prepare') {
                        Throw-PhpError 'TypeError' ('PDO::ATTR_STATEMENT_CLASS constructor_args must be of type ?array, ' + (Get-PhpBuiltinTypeName $items[1]) + ' given')
                    }
                    Throw-PhpError 'TypeError' ($callerName + '(): ' + $argDesc + ' PDO::ATTR_STATEMENT_CLASS constructor_args must be of type ?array, ' + (Get-PhpBuiltinTypeName $items[1]) + ' given')
                }
                $cArgsArr = $items[1]
                $cArgs = @($items[1].Items.Values)
            }
            return @($canonCls, $cArgs, $cArgsArr)
        }
        function Invoke-PhpPdoSetError($pdoState, $stmtState, [string]$sqlState, $driverCode, [string]$driverMsg, [string]$opDisp, [bool]$forceException = $false) {
            $errInfoArr = New-PhpPdoErrorInfoArray $sqlState $driverCode $driverMsg
            if ($null -ne $pdoState) {
                $pdoState.LastSqlState = $sqlState
                $pdoState.LastDriverCode = $driverCode
                $pdoState.LastDriverMsg = $driverMsg
            }
            if ($null -ne $stmtState) {
                $stmtState.LastSqlState = $sqlState
                $stmtState.LastDriverCode = $driverCode
                $stmtState.LastDriverMsg = $driverMsg
            }
            $prefix = if ($sqlState -ceq '23000') { 'Integrity constraint violation' } else { 'General error' }
            $fullMsg = if ([string]::IsNullOrEmpty($driverMsg)) {
                "SQLSTATE[$sqlState]: $prefix"
            } elseif ($null -ne $driverCode) {
                "SQLSTATE[$sqlState]: $prefix`: $driverCode $driverMsg"
            } else {
                "SQLSTATE[$sqlState]: $prefix`: $driverMsg"
            }
            $errMode = if ($forceException) { 2 } elseif ($null -ne $pdoState) { [int]$pdoState.Attributes[3] } else { 2 }
            if ($errMode -eq 2) {
                Throw-PhpObject (New-PhpPdoExceptionObject $fullMsg $sqlState $errInfoArr)
            }
            if ($errMode -eq 1) {
                Write-PhpDiagnostic 2 ($opDisp + '(): ' + $fullMsg)
                if ($opDisp -cin @('PDOStatement::fetch', 'PDOStatement::fetchAll') -and $null -eq $driverCode -and -not [string]::IsNullOrEmpty($driverMsg)) {
                    Write-PhpDiagnostic 2 ($opDisp + '(): SQLSTATE[' + $sqlState + ']: ' + $prefix)
                }
            }
            return $false
        }
        function Clear-PhpPdoError($pdoState, $stmtState = $null) {
            if ($null -ne $pdoState) {
                $pdoState.LastSqlState = '00000'
                $pdoState.LastDriverCode = $null
                $pdoState.LastDriverMsg = $null
            }
            if ($null -ne $stmtState) {
                $stmtState.LastSqlState = '00000'
                $stmtState.LastDriverCode = $null
                $stmtState.LastDriverMsg = $null
            }
        }
        function Resolve-PhpPdoDsn([string]$dsn) {
            if ($dsn.StartsWith('uri:', [System.StringComparison]::OrdinalIgnoreCase)) {
                Write-PhpDiagnostic 8192 'Looking up the DSN from a URI is deprecated due to possible security concerns with DSNs coming from remote URIs'
                $u = $dsn.Substring(4)
                if ($u.StartsWith('file://', [System.StringComparison]::OrdinalIgnoreCase)) { $u = $u.Substring(7) }
                elseif ($u.StartsWith('file:', [System.StringComparison]::OrdinalIgnoreCase)) { $u = $u.Substring(5) }
                $resolvedUri = Resolve-PhpFilesystemPath $u $false
                if (-not (Test-PhpOpenBasedir $resolvedUri 'PDO::__construct' $false)) {
                    $obVal = if ($state.Ini.ContainsKey('open_basedir')) { [string]$state.Ini['open_basedir'] } else { '' }
                    $prevEx = New-PhpPdoExceptionObject ("PDO::__construct(): open_basedir restriction in effect. File($resolvedUri) is not within the allowed path(s): ($obVal)") 'HY000' $null
                    Throw-PhpObject (New-PhpPdoExceptionObject ('open_basedir prohibits opening ' + $u) 'HY000' $null $prevEx)
                }
                if (-not [IO.File]::Exists($resolvedUri)) {
                    Throw-PhpObject (New-PhpPdoExceptionObject 'invalid data source name' 'HY000' $null)
                }
                $lines = [IO.File]::ReadAllLines($resolvedUri)
                $dsn = if ($lines.Length -gt 0) { $lines[0].Trim() } else { '' }
            }
            $colIdx = $dsn.IndexOf(':')
            if ($colIdx -lt 0) {
                Throw-PhpObject (New-PhpPdoExceptionObject 'PDO::__construct(): Argument #1 ($dsn) must be a valid data source name' 'HY000' $null)
            }
            if ($colIdx -eq 0) {
                Throw-PhpObject (New-PhpPdoExceptionObject 'invalid data source name' 'HY000' $null)
            }
            $drv = $dsn.Substring(0, $colIdx).ToLowerInvariant()
            $rest = $dsn.Substring($colIdx + 1)
            if ($drv -cne 'sqlite' -and $drv -cne 'sqlite2') {
                Throw-PhpObject (New-PhpPdoExceptionObject 'could not find driver' '00000' $null)
            }
            if ($drv -ceq 'sqlite2') {
                Throw-PhpObject (New-PhpPdoExceptionObject 'could not find driver' '00000' $null)
            }
            $openTarget = $rest
            $obValStr = if ($state.Ini.ContainsKey('open_basedir')) { [string]$state.Ini['open_basedir'] } else { '' }
            if (-not [string]::IsNullOrEmpty($rest) -and $rest -cne ':memory:') {
                if ($rest.StartsWith('file:', [System.StringComparison]::OrdinalIgnoreCase)) {
                    $uPath = $rest.Substring(5)
                    $qIdx = $uPath.IndexOf('?')
                    $queryPart = ''
                    if ($qIdx -ge 0) {
                        $queryPart = $uPath.Substring($qIdx)
                        $uPath = $uPath.Substring(0, $qIdx)
                    }
                    $hIdx = $uPath.IndexOf('#')
                    if ($hIdx -ge 0) { $uPath = $uPath.Substring(0, $hIdx) }
                    if ($uPath.StartsWith('///', [System.StringComparison]::Ordinal)) {
                        $uPath = $uPath.Substring(2)
                        if ($uPath.Length -ge 3 -and $uPath[0] -eq '/' -and [char]::IsLetter($uPath[1]) -and $uPath[2] -eq ':') {
                            $uPath = $uPath.Substring(1)
                        }
                    } elseif ($uPath.StartsWith('//localhost/', [System.StringComparison]::OrdinalIgnoreCase)) {
                        $uPath = $uPath.Substring(11)
                    } elseif ($uPath.StartsWith('//', [System.StringComparison]::Ordinal)) {
                        $uPath = $uPath.Substring(2)
                    }
                    $decodedUriPath = [Uri]::UnescapeDataString($uPath)
                    $isMemUri = ($decodedUriPath -ceq ':memory:' -or $queryPart.IndexOf('mode=memory', [System.StringComparison]::OrdinalIgnoreCase) -ge 0)
                    if (-not $isMemUri -and -not [string]::IsNullOrEmpty($decodedUriPath)) {
                        $resolvedUriCheck = Resolve-PhpFilesystemPath $decodedUriPath $false
                        if (-not (Test-PhpOpenBasedir $resolvedUriCheck 'PDO::__construct' $false)) {
                            Throw-PhpObject (New-PhpPdoExceptionObject ('open_basedir prohibits opening ' + $rest) 'HY000' $null)
                        }
                    }
                } else {
                    $openTarget = Resolve-PhpFilesystemPath $rest $false
                    if (-not (Test-PhpOpenBasedir $openTarget 'PDO::__construct' $false)) {
                        $prevEx = New-PhpPdoExceptionObject ("PDO::__construct(): open_basedir restriction in effect. File($openTarget) is not within the allowed path(s): ($obValStr)") 'HY000' $null
                        Throw-PhpObject (New-PhpPdoExceptionObject ('open_basedir prohibits opening ' + $rest) 'HY000' $null $prevEx)
                    }
                }
            }
            return [pscustomobject]@{ Driver = 'sqlite'; Path = $openTarget; RawPath = $rest }
        }
        function New-PhpObjectUninit([string]$clsName) {
            Ensure-PhpPrelude
            $resolvedCls = Resolve-PhpClass $clsName
            if ([string]::IsNullOrEmpty($resolvedCls) -or -not $state.Classes.ContainsKey($resolvedCls)) {
                Throw-PhpError 'Error' ('Class "' + $clsName + '" not found')
            }
            if ([bool]$state.Classes[$resolvedCls].Abstract) {
                Throw-PhpError 'Error' ('Cannot instantiate abstract class ' + (Format-PhpClassDisplayName $resolvedCls))
            }
            $chain = Get-PhpClassChain $resolvedCls
            $obj = [pscustomobject]@{
                PhpType = 'object'; Id = (New-PhpObjectId); Class = $resolvedCls
                Props = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                PrivateProps = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
            }
            if (-not $state.ParsingInternalPrelude) { [void]$state.TrackedObjects.Add($obj) }
            Initialize-PhpObjectProperties $obj $chain $false
            return $obj
        }
        function Set-PhpPdoObjColumnProperty($obj, [string]$propName, $val, [bool]$forFetchInto = $false) {
            if ($null -eq $obj) { return }
            $cls = [string]$obj.Class
            if ($cls -cne 'stdClass' -and $cls -cne 'PDORow') {
                $propInfo = Find-PhpProperty $cls $propName $false
                if ($forFetchInto -and $null -ne $propInfo) {
                    if ($propInfo.Visibility -ceq 'private' -and $state.ClassContext -cne $propInfo.Owner) {
                        Throw-PhpError 'Error' ('Cannot access private property ' + $cls + '::$' + $propName)
                    }
                    if ($propInfo.Visibility -ceq 'protected') {
                        $inRel = (-not [string]::IsNullOrEmpty([string]$state.ClassContext)) -and ((Test-PhpInstanceOf $state.ClassContext $propInfo.Owner) -or (Test-PhpInstanceOf $propInfo.Owner $state.ClassContext))
                        if (-not $inRel) {
                            Throw-PhpError 'Error' ('Cannot access protected property ' + $cls + '::$' + $propName)
                        }
                    }
                }
                if ($null -ne $propInfo -and $null -ne $val -and $propInfo.PSObject.Properties['TypeName'] -and -not [string]::IsNullOrEmpty([string]$propInfo.TypeName)) {
                    $tn = ([string]$propInfo.TypeName).TrimStart('?').ToLowerInvariant()
                    switch ($tn) {
                        'int' { $val = [long](Convert-PhpCast $val 'int') }
                        'float' { $val = [double](Convert-PhpCast $val 'float') }
                        'bool' { $val = [bool](Is-Truthy $val) }
                        'string' { $val = Convert-PhpCast $val 'string' }
                    }
                }
                if ($null -eq $propInfo) {
                    $mSet = Find-OptionalPhpMethod $cls '__set'
                    if ($null -ne $mSet) {
                        [void](Invoke-PhpMethod $obj '__set' @((To-PhpBytes $propName), $val))
                        return
                    }
                }
            }
            $obj.Props[$propName] = $val
        }
        function Convert-PhpPdoParamToSqlite3Val($val, [long]$rawType) {
            if (Is-PhpRefCell $val) { $val = $val.Value }
            $t = [int]($rawType -band 0xFF)
            if ($t -eq 0) { return [AllPhp.Sqlite3Runtime.Sqlite3Val]::MakeNull() }
            if ($null -eq $val) { return [AllPhp.Sqlite3Runtime.Sqlite3Val]::MakeNull() }
            if ($t -eq 5) {
                $iv = if (Is-Truthy $val) { [long]1 } else { [long]0 }
                return [AllPhp.Sqlite3Runtime.Sqlite3Val]::MakeInt($iv)
            }
            if ($t -eq 1) {
                $iv = if ($val -is [bool]) { if ($val) { [long]1 } else { [long]0 } } else { [long](Convert-PhpCast $val 'int') }
                return [AllPhp.Sqlite3Runtime.Sqlite3Val]::MakeInt($iv)
            }
            if ($t -eq 3) {
                if ($val -is [psobject] -and $val.PSObject.Properties['ResourceType'] -and $val.ResourceType -ceq 'stream') {
                    $streamBytes = Invoke-PhpBuiltinFunction 'stream_get_contents' @($val)
                    return [AllPhp.Sqlite3Runtime.Sqlite3Val]::MakeBlob((Convert-PhpToSqlite3Bytes $streamBytes))
                }
                return [AllPhp.Sqlite3Runtime.Sqlite3Val]::MakeBlob((Convert-PhpToSqlite3Bytes $val))
            }
            return [AllPhp.Sqlite3Runtime.Sqlite3Val]::MakeText((Convert-PhpToSqlite3Bytes $val))
        }
        function Convert-PhpPdoCellValue($sv, $pdoState) {
            $oracleNulls = if ($null -ne $pdoState) { [int]$pdoState.Attributes[11] } else { 0 }
            $stringify = if ($null -ne $pdoState) { [bool]$pdoState.Attributes[17] } else { $false }
            if ($null -eq $sv -or $sv.Kind -eq [AllPhp.Sqlite3Runtime.Sqlite3ValKind]::Null) {
                if ($oracleNulls -eq 2) { return [AllPhp.ByteValues.PhpBytes]::Empty }
                return $null
            }
            if ($sv.Kind -eq [AllPhp.Sqlite3Runtime.Sqlite3ValKind]::Int64) {
                $iv = [long]$sv.IntVal
                if ($stringify) { return (To-PhpBytes ([string]$iv)) }
                return $iv
            }
            if ($sv.Kind -eq [AllPhp.Sqlite3Runtime.Sqlite3ValKind]::Double) {
                $dv = [double]$sv.DoubleVal
                if ($stringify) { return (To-PhpBytes (Convert-PhpCast $dv 'string')) }
                return $dv
            }
            $pb = [AllPhp.ByteValues.PhpBytes]::FromBytes($sv.BytesVal)
            if ($oracleNulls -eq 1 -and $pb.Length -eq 0) { return $null }
            return $pb
        }
        function Format-PhpPdoColName([string]$colName, $pdoState, $st, [int]$colIdx) {
            $outName = $colName
            if ($null -ne $pdoState -and [bool]$pdoState.Attributes[14] -and $null -ne $st) {
                $tbl = $st.ColumnTableAt($colIdx)
                if (-not [string]::IsNullOrEmpty($tbl)) { $outName = $tbl + '.' + $outName }
            }
            $caseMode = if ($null -ne $pdoState) { [int]$pdoState.Attributes[8] } else { 0 }
            if ($caseMode -eq 1) { return $outName.ToUpperInvariant() }
            if ($caseMode -eq 2) { return $outName.ToLowerInvariant() }
            return $outName
        }
        function Apply-PhpPdoBoundColumns($stmtState, $pdoState, $row) {
            if ($null -eq $stmtState.BoundColumns -or $stmtState.BoundColumns.Count -eq 0) { return }
            $nCols = if ($null -ne $row.Values) { $row.Values.Count } else { 0 }
            $st = $stmtState.Stmt
            foreach ($bc in $stmtState.BoundColumns.Values) {
                if ($null -eq $bc.RefCell) { continue }
                $targetIdx = -1
                if ($bc.IsNumeric) {
                    $idx1 = [int]$bc.ColKey
                    if ($idx1 -ge 1 -and $idx1 -le $nCols) { $targetIdx = $idx1 - 1 }
                } else {
                    $want = [string]$bc.ColKey
                    for ($ci = 0; $ci -lt $nCols; $ci++) {
                        $rawNm = if ($null -ne $row.ColNames -and $ci -lt $row.ColNames.Length) { [string]$row.ColNames[$ci] } else { [string]$ci }
                        $fmtNm = Format-PhpPdoColName $rawNm $pdoState $st $ci
                        if ($fmtNm -ceq $want -or $rawNm -ceq $want) { $targetIdx = $ci; break }
                    }
                }
                if ($targetIdx -lt 0) { continue }
                $pv = Convert-PhpPdoCellValue $row.Values[$targetIdx] $pdoState
                if ($null -ne $pv) {
                    $bt = [int]($bc.Type -band 0xFF)
                    if ($bt -eq 1) { $pv = [long](Convert-PhpCast $pv 'int') }
                    elseif ($bt -eq 5) { $pv = [bool](Is-Truthy $pv) }
                    elseif ($bt -eq 2) { $pv = Convert-PhpCast $pv 'string' }
                }
                $bc.RefCell.Value = $pv
            }
        }
        function Build-PhpPdoRowValue($stmtObj, $stmtState, $row, [int]$rawMode, $explicitFetchArgs) {
            $pdoState = $stmtState.DbState
            $st = $stmtState.Stmt
            Apply-PhpPdoBoundColumns $stmtState $pdoState $row
            $baseMode = $rawMode -band 0xFFFF
            if ($baseMode -eq 0) {
                $defM = if ($null -ne $stmtState.DefaultFetchMode) { [int]$stmtState.DefaultFetchMode } else { [int]$pdoState.Attributes[19] }
                $rawMode = $defM -bor ($rawMode -band 0xFFFF0000)
                $baseMode = $rawMode -band 0xFFFF
                if ($baseMode -eq 0) { $baseMode = 4 }
            }
            $nCols = if ($null -ne $row.Values) { $row.Values.Count } else { 0 }
            [object[]]$expArr = @()
            if ($null -ne $explicitFetchArgs) {
                if ($explicitFetchArgs -is [System.Array]) { $expArr = [object[]]$explicitFetchArgs }
                else { $expArr = [object[]]@($explicitFetchArgs) }
            }
            [object[]]$stmtArr = @()
            if ($null -ne $stmtState.FetchArgs) {
                if ($stmtState.FetchArgs -is [System.Array]) { $stmtArr = [object[]]$stmtState.FetchArgs }
                else { $stmtArr = [object[]]@($stmtState.FetchArgs) }
            }
            [object[]]$fArgs = $stmtArr
            if ($expArr.Length -gt 0) { $fArgs = $expArr }
            switch ($baseMode) {
                2 {
                    $arr = New-PhpArray
                    for ($i = 0; $i -lt $nCols; $i++) {
                        $rawNm = if ($null -ne $row.ColNames -and $i -lt $row.ColNames.Length) { [string]$row.ColNames[$i] } else { [string]$i }
                        $cn = Format-PhpPdoColName $rawNm $pdoState $st $i
                        Set-PhpArrayItem $arr $cn (Convert-PhpPdoCellValue $row.Values[$i] $pdoState) $false
                    }
                    return $arr
                }
                3 {
                    $arr = New-PhpArray
                    for ($i = 0; $i -lt $nCols; $i++) {
                        Set-PhpArrayItem $arr ([long]$i) (Convert-PhpPdoCellValue $row.Values[$i] $pdoState) $false
                    }
                    return $arr
                }
                4 {
                    $arr = New-PhpArray
                    for ($i = 0; $i -lt $nCols; $i++) {
                        $pv = Convert-PhpPdoCellValue $row.Values[$i] $pdoState
                        $rawNm = if ($null -ne $row.ColNames -and $i -lt $row.ColNames.Length) { [string]$row.ColNames[$i] } else { [string]$i }
                        $cn = Format-PhpPdoColName $rawNm $pdoState $st $i
                        Set-PhpArrayItem $arr $cn $pv $false
                        $numK = To-PhpKey ([long]$i)
                        if (-not $arr.Items.Contains($numK)) {
                            Set-PhpArrayItem $arr ([long]$i) $pv $false
                        }
                    }
                    return $arr
                }
                11 {
                    $arr = New-PhpArray
                    for ($i = 0; $i -lt $nCols; $i++) {
                        $pv = Convert-PhpPdoCellValue $row.Values[$i] $pdoState
                        $rawNm = if ($null -ne $row.ColNames -and $i -lt $row.ColNames.Length) { [string]$row.ColNames[$i] } else { [string]$i }
                        $cn = Format-PhpPdoColName $rawNm $pdoState $st $i
                        $keyObj = To-PhpKey $cn
                        if ($arr.Items.Contains($keyObj)) {
                            $ex = $arr.Items[$keyObj]
                            if (Is-PhpArray $ex) {
                                Set-PhpArrayItem $ex $null $pv $true
                            } else {
                                $sub = New-PhpArray
                                Set-PhpArrayItem $sub $null $ex $true
                                Set-PhpArrayItem $sub $null $pv $true
                                $arr.Items[$keyObj] = $sub
                            }
                        } else {
                            Set-PhpArrayItem $arr $cn $pv $false
                        }
                    }
                    return $arr
                }
                5 {
                    $obj = New-PhpStdObject
                    for ($i = 0; $i -lt $nCols; $i++) {
                        $rawNm = if ($null -ne $row.ColNames -and $i -lt $row.ColNames.Length) { [string]$row.ColNames[$i] } else { [string]$i }
                        $cn = Format-PhpPdoColName $rawNm $pdoState $st $i
                        Set-PhpPdoObjColumnProperty $obj $cn (Convert-PhpPdoCellValue $row.Values[$i] $pdoState)
                    }
                    return $obj
                }
                1 {
                    $obj = if ($null -ne $stmtState.LazyRow) { $stmtState.LazyRow } else { New-PhpObjectUninit 'PDORow' }
                    $stmtState.LazyRow = $obj
                    $qStr = if ($stmtObj.Props.ContainsKey('queryString')) { $stmtObj.Props['queryString'] } else { [AllPhp.ByteValues.PhpBytes]::Empty }
                    $obj.Props.Clear()
                    $obj.Props['queryString'] = $qStr
                    $colVals = @()
                    $colNames = @()
                    for ($i = 0; $i -lt $nCols; $i++) {
                        $rawNm = if ($null -ne $row.ColNames -and $i -lt $row.ColNames.Length) { [string]$row.ColNames[$i] } else { [string]$i }
                        $cn = Format-PhpPdoColName $rawNm $pdoState $st $i
                        $cv = Convert-PhpPdoCellValue $row.Values[$i] $pdoState
                        $colVals += ,$cv
                        $colNames += ,$cn
                        if ($cn -cne 'queryString') {
                            $obj.Props[$cn] = $cv
                        }
                    }
                    $obj | Add-Member -NotePropertyName PdoRowCols -NotePropertyValue ([pscustomobject]@{ Values = $colVals; Names = $colNames }) -Force
                    return $obj
                }
                6 { return $true }
                7 {
                    $colIdx = if ($null -ne $fArgs -and $fArgs.Count -gt 0 -and $null -ne $fArgs[0]) { [int](Convert-PhpCast $fArgs[0] 'int') } else { 0 }
                    if ($colIdx -lt 0 -or $colIdx -ge $nCols) { return $false }
                    return (Convert-PhpPdoCellValue $row.Values[$colIdx] $pdoState)
                }
                8 {
                    $startCol = 0
                    $clsName = 'stdClass'
                    if ($null -ne $fArgs -and $fArgs.Count -gt 0 -and $null -ne $fArgs[0]) {
                        $clsName = if (Is-PhpStringValue $fArgs[0]) { Get-PhpHostText $fArgs[0] } else { Get-PhpHostText (ConvertTo-PhpBuiltinBytes $fArgs[0] 'PDOStatement::fetch' 1 'class') }
                    }
                    $ctorPhpArr = $null
                    $ctorArgsList = @()
                    if ($null -ne $fArgs -and $fArgs.Count -ge 2 -and (Is-PhpArray $fArgs[1])) {
                        $ctorPhpArr = $fArgs[1]
                        $ctorArgsList = @($fArgs[1].Items.Values)
                    }
                    if (($rawMode -band 262144) -ne 0 -and $nCols -gt 0) {
                        $origFallback = $clsName
                        $c0 = Convert-PhpPdoCellValue $row.Values[0] $pdoState
                        if ($null -ne $c0) {
                            $candCls = if (Is-PhpStringValue $c0) { Get-PhpHostText $c0 } else { Get-PhpHostText (To-PhpBytes $c0) }
                            $candTrim = $candCls.TrimStart('\')
                            $candRes = if ([string]::IsNullOrEmpty($candTrim)) { '' } else { Resolve-PhpClass $candTrim }
                            if ([string]::IsNullOrEmpty($candRes) -or -not $state.Classes.ContainsKey($candRes)) {
                                [void](Invoke-PhpAutoload $candTrim)
                                $candRes = Resolve-PhpClass $candTrim
                            }
                            $clsName = if (-not [string]::IsNullOrEmpty($candRes) -and $state.Classes.ContainsKey($candRes)) { [string]$state.Classes[$candRes].Name } else { $origFallback }
                        }
                        $startCol = 1
                    }
                    $obj = New-PhpObjectUninit $clsName
                    if (($rawMode -band 524288) -ne 0) {
                        $serVal = if ($startCol -lt $nCols) { Convert-PhpPdoCellValue $row.Values[$startCol] $pdoState } else { [AllPhp.ByteValues.PhpBytes]::Empty }
                        [void](Invoke-PhpMethod $obj 'unserialize' @($serVal))
                        return $obj
                    }
                    $propsLate = (($rawMode -band 1048576) -ne 0)
                    $ctor = if ([string]$obj.Class -cne 'stdClass') { Find-OptionalPhpMethod ([string]$obj.Class) '__construct' } else { $null }
                    if (-not $propsLate) {
                        for ($i = $startCol; $i -lt $nCols; $i++) {
                            $rawNm = if ($null -ne $row.ColNames -and $i -lt $row.ColNames.Length) { [string]$row.ColNames[$i] } else { [string]$i }
                            $cn = Format-PhpPdoColName $rawNm $pdoState $st $i
                            Set-PhpPdoObjColumnProperty $obj $cn (Convert-PhpPdoCellValue $row.Values[$i] $pdoState)
                        }
                    }
                    if ($null -ne $ctor) {
                        [object[]]$invokeCtorArgs = $ctorArgsList
                        if ($null -ne $ctorPhpArr) {
                            $rawCArgs = Get-PhpCallbackArrayArguments $ctorPhpArr
                            $ctorCallee = New-PhpArray
                            Set-PhpArrayItem $ctorCallee ([long]0) $obj $false
                            Set-PhpArrayItem $ctorCallee ([long]1) (To-PhpBytes '__construct') $false
                            [object[]]$invokeCtorArgs = Prepare-PhpCallbackValues $ctorCallee $rawCArgs
                        }
                        [void](Invoke-PhpCallable $ctor $invokeCtorArgs $obj $ctor.Owner)
                    }
                    if ($propsLate) {
                        for ($i = $startCol; $i -lt $nCols; $i++) {
                            $rawNm = if ($null -ne $row.ColNames -and $i -lt $row.ColNames.Length) { [string]$row.ColNames[$i] } else { [string]$i }
                            $cn = Format-PhpPdoColName $rawNm $pdoState $st $i
                            Set-PhpPdoObjColumnProperty $obj $cn (Convert-PhpPdoCellValue $row.Values[$i] $pdoState)
                        }
                    }
                    return $obj
                }
                12 {
                    if ($nCols -ne 2) {
                        return (Invoke-PhpPdoSetError $pdoState $stmtState 'HY000' $null 'PDO::FETCH_KEY_PAIR fetch mode requires the result set to contain exactly 2 columns.' 'PDOStatement::fetch')
                    }
                    $arr = New-PhpArray
                    $k0 = Convert-PhpPdoCellValue $row.Values[0] $pdoState
                    $v1 = Convert-PhpPdoCellValue $row.Values[1] $pdoState
                    Set-PhpArrayItem $arr $k0 $v1 $false
                    return $arr
                }
                9 {
                    $obj = if ($null -ne $fArgs -and $fArgs.Count -gt 0) { $fArgs[0] } else { $null }
                    if ($null -eq $obj -or -not (Is-PhpObject $obj)) {
                        return (Invoke-PhpPdoSetError $pdoState $stmtState 'HY000' $null 'No fetch-into object specified.' 'PDOStatement::fetch')
                    }
                    for ($i = 0; $i -lt $nCols; $i++) {
                        $rawNm = if ($null -ne $row.ColNames -and $i -lt $row.ColNames.Length) { [string]$row.ColNames[$i] } else { [string]$i }
                        $cn = Format-PhpPdoColName $rawNm $pdoState $st $i
                        Set-PhpPdoObjColumnProperty $obj $cn (Convert-PhpPdoCellValue $row.Values[$i] $pdoState) $true
                    }
                    return $obj
                }
                10 {
                    $cb = if ($null -ne $fArgs -and $fArgs.Count -gt 0) { $fArgs[0] } else { $null }
                    $fnVals = @()
                    for ($i = 0; $i -lt $nCols; $i++) {
                        $fnVals += ,(Convert-PhpPdoCellValue $row.Values[$i] $pdoState)
                    }
                    return (Invoke-PhpValueCallable $cb $fnVals 'PDOStatement::fetchAll')
                }
                default {
                    $arr = New-PhpArray
                    for ($i = 0; $i -lt $nCols; $i++) {
                        $pv = Convert-PhpPdoCellValue $row.Values[$i] $pdoState
                        $rawNm = if ($null -ne $row.ColNames -and $i -lt $row.ColNames.Length) { [string]$row.ColNames[$i] } else { [string]$i }
                        $cn = Format-PhpPdoColName $rawNm $pdoState $st $i
                        Set-PhpArrayItem $arr $cn $pv $false
                        Set-PhpArrayItem $arr ([long]$i) $pv $false
                    }
                    return $arr
                }
            }
        }
        function New-PhpPdoStatementObject($pdoObj, $pdoState, $st, $sqlTextOrBytes, $overrideStmtClass = $null) {
            $attrStmt = if ($null -ne $overrideStmtClass) { $overrideStmtClass } else { $pdoState.Attributes[13] }
            $stmtCls = if ($null -ne $attrStmt -and $attrStmt.Count -ge 1) { [string]$attrStmt[0] } else { 'PDOStatement' }
            [object[]]$stmtCtorArgs = @()
            if ($null -ne $attrStmt -and $attrStmt.Count -ge 2 -and $null -ne $attrStmt[1]) { $stmtCtorArgs = [object[]]@($attrStmt[1]) }
            $stmtCtorArgsArr = if ($null -ne $attrStmt -and $attrStmt.Count -ge 3 -and (Is-PhpArray $attrStmt[2])) { $attrStmt[2] } else { $null }
            $obj = New-PhpObjectUninit $stmtCls
            $obj.Props['queryString'] = if ($sqlTextOrBytes -is [AllPhp.ByteValues.PhpBytes]) { $sqlTextOrBytes } else { To-PhpBytes ([string]$sqlTextOrBytes) }
            $sState = [pscustomobject]@{
                DbObj = $pdoObj
                DbState = $pdoState
                Stmt = $st
                BoundParams = @{}
                BoundColumns = [ordered]@{}
                DefaultFetchMode = $null
                FetchArgs = [object[]]@()
                LastRowCount = [long]0
                LastSqlState = ''
                LastDriverCode = $null
                LastDriverMsg = $null
                ExplainMode = [long]0
                Executed = $false
                Eof = $false
                InFetch = $false
                LazyRow = $null
            }
            $obj | Add-Member -NotePropertyName PdoStmtState -NotePropertyValue $sState -Force
            if ($stmtCls -cne 'PDOStatement') {
                $ctor = Find-OptionalPhpMethod ([string]$obj.Class) '__construct'
                if ($null -ne $ctor) {
                    [object[]]$invokeStmtCtor = $stmtCtorArgs
                    if ($null -ne $stmtCtorArgsArr) {
                        $rawArgsS = Get-PhpCallbackArrayArguments $stmtCtorArgsArr
                        $wrapClS = [pscustomobject]@{ PhpType = 'closure'; Definition = $ctor; BoundThis = $obj }
                        [object[]]$invokeStmtCtor = Prepare-PhpCallbackValues $wrapClS $rawArgsS
                    }
                    [void](Invoke-PhpCallable $ctor $invokeStmtCtor $obj $ctor.Owner)
                }
            }
            return $obj
        }
        function Initialize-PhpPdoInstance($obj, [string]$dsn, $user, $pass, $optArr) {
            $parsed = Resolve-PhpPdoDsn $dsn
            $flags = [long]6
            $attrs = @{
                0 = $true; 1 = [long]0; 2 = [long]60; 3 = [long]2; 8 = [long]0; 11 = [long]0; 12 = $false
                13 = @('PDOStatement', @(), $null); 14 = $false; 15 = $false; 16 = 'sqlite'
                17 = $false; 19 = [long]4; 20 = $false; 21 = [long]2
                1000 = [long]6; 1002 = $false; 1005 = [long]0
            }
            if (Is-PhpArray $optArr) {
                $kOpenFlags = To-PhpKey ([long]1000)
                if ($optArr.Items.Contains($kOpenFlags)) {
                    $fv = $optArr.Items[$kOpenFlags]; if (Is-PhpRefCell $fv) { $fv = $fv.Value }
                    $flags = [long](Convert-PhpCast $fv 'int')
                    $attrs[1000] = $flags
                }
            }
            $openRes = [AllPhp.Sqlite3Runtime.Sqlite3Db]::Open($parsed.Path, [int]$flags, $false)
            if (-not $openRes.Ok) {
                $errInf = New-PhpPdoErrorInfoArray 'HY000' ([long]$openRes.ErrorCode) ([string]$openRes.ErrorMessage)
                $exObj = New-PhpPdoExceptionObject ('SQLSTATE[HY000] [' + $openRes.ErrorCode + '] ' + $openRes.ErrorMessage) 'HY000' $errInf
                $exObj.Props['code'] = [long]$openRes.ErrorCode
                Throw-PhpObject $exObj
            }
            $db = [AllPhp.Sqlite3Runtime.Sqlite3Db]::TakeLastOpenedDb()
            $db.EnableExceptions = $true
            [void](Register-PhpOpenResource ([pscustomobject]@{ StreamKind = 'sqlite3_db'; Sqlite3Db = $db; IsPhpResource = $false; IsClosed = $false }))
            $pState = [pscustomobject]@{
                Db = $db
                Dsn = $dsn
                FilePath = $parsed.Path
                Attributes = $attrs
                LastSqlState = ''
                LastDriverCode = $null
                LastDriverMsg = $null
            }
            $obj | Add-Member -NotePropertyName PdoState -NotePropertyValue $pState -Force
            if ($state.Ini.ContainsKey('open_basedir') -and -not [string]::IsNullOrEmpty([string]$state.Ini['open_basedir'])) {
                Ensure-PhpSqlite3CallbackDelegates
                [int]$obAuthId = 0
                if ($db.SetAuthorizer($true, [ref]$obAuthId) -eq 0) {
                    if (-not $state.ContainsKey('Sqlite3Callbacks') -or $null -eq $state['Sqlite3Callbacks']) { $state['Sqlite3Callbacks'] = @{} }
                    $state['Sqlite3Callbacks'][$obAuthId] = [pscustomobject]@{ Kind = 'auth'; Fn = $null }
                }
            }
            if (Is-PhpArray $optArr) {
                foreach ($ok in $optArr.Items.Keys) {
                    $ak = [int](Convert-PhpCast (Get-PhpKeyValue $ok) 'int')
                    if ($ak -eq 1000) { continue }
                    $ov = $optArr.Items[$ok]; if (Is-PhpRefCell $ov) { $ov = $ov.Value }
                    [void](Invoke-PhpPdoSetAttribute $obj $pState $ak $ov)
                }
            }
        }
        function Invoke-PhpPdoSetAttribute($pdoObj, $pState, [int]$attr, $val) {
            if ($attr -in @(2, 3, 8, 11, 19, 21)) {
                if ($null -eq $val -or (Is-PhpArray $val) -or (Is-PhpObject $val) -or ((Is-PhpStringValue $val) -and -not ((Get-PhpHostText $val) -cmatch '^-?[0-9]+$'))) {
                    Throw-PhpError 'TypeError' ('Attribute value must be of type int for selected attribute, ' + (Get-PhpBuiltinTypeName $val) + ' given')
                }
            }
            if ($attr -in @(14, 17, 1002)) {
                if ($null -eq $val -or (Is-PhpStringValue $val) -or (Is-PhpArray $val) -or (Is-PhpObject $val)) {
                    Throw-PhpError 'TypeError' ('Attribute value must be of type bool for selected attribute, ' + (Get-PhpBuiltinTypeName $val) + ' given')
                }
            }
            switch ($attr) {
                3 {
                    $v = [long](Convert-PhpCast $val 'int')
                    if ($v -notin @([long]0, [long]1, [long]2)) { return $false }
                    $pState.Attributes[3] = $v; return $true
                }
                8 {
                    $v = [long](Convert-PhpCast $val 'int')
                    if ($v -notin @([long]0, [long]1, [long]2)) { return $false }
                    $pState.Attributes[8] = $v; return $true
                }
                11 {
                    $v = [long](Convert-PhpCast $val 'int')
                    if ($v -notin @([long]0, [long]1, [long]2)) { return $false }
                    $pState.Attributes[11] = $v; return $true
                }
                17 { $pState.Attributes[17] = [bool](Convert-PhpCast $val 'bool'); return $true }
                14 { $pState.Attributes[14] = [bool](Convert-PhpCast $val 'bool'); return $true }
                19 {
                    $v = [long](Convert-PhpCast $val 'int')
                    $pState.Attributes[19] = $v; return $true
                }
                21 { $pState.Attributes[21] = [long](Convert-PhpCast $val 'int'); return $true }
                2 {
                    $sec = [long](Convert-PhpCast $val 'int')
                    $pState.Attributes[2] = $sec
                    [void]$pState.Db.BusyTimeout([int]$sec * 1000)
                    return $true
                }
                1002 {
                    $b = [bool](Convert-PhpCast $val 'bool')
                    $pState.Attributes[1002] = $b
                    return [bool]$pState.Db.EnableExtendedResultCodes($b)
                }
                1005 {
                    if ((Is-PhpStringValue $val) -or -not ($val -is [int] -or $val -is [long])) {
                        $vTxt = if (Is-PhpStringValue $val) { Get-PhpHostText $val } else { '' }
                        if (-not ($vTxt -cmatch '^[0-9]+$')) { return $false }
                    }
                    $v = [long](Convert-PhpCast $val 'int')
                    if ($v -notin @([long]0, [long]1, [long]2)) { return $false }
                    $pState.Attributes[1005] = $v; return $true
                }
                13 {
                    $spec = Resolve-PhpPdoStatementClassSpec $val 'PDO::setAttribute' 'Argument #2 ($value)'
                    $pState.Attributes[13] = $spec
                    return $true
                }
            }
            return $false
        }
        function Sync-PhpPdoBoundParams($sState) {
            if ($null -eq $sState.Stmt -or $null -eq $sState.BoundParams) { return }
            foreach ($k in @($sState.BoundParams.Keys)) {
                $bp = $sState.BoundParams[$k]
                $v = if ($null -ne $bp.RefCell) { $bp.RefCell.Value } else { $bp.ValueSnapshot }
                if ((($bp.Type -band 0xFF) -eq 3) -and $null -ne $v -and $v.PSObject.Properties['ResourceType'] -and $v.ResourceType -ceq 'stream') {
                    $streamBytes = Invoke-PhpBuiltinFunction 'stream_get_contents' @($v)
                    $v = $streamBytes
                    if ($null -ne $bp.RefCell) { $bp.RefCell.Value = $streamBytes }
                }
                $sv = Convert-PhpPdoParamToSqlite3Val $v ([long]$bp.Type)
                [void]$sState.Stmt.BindVal([int]$k, $sv)
            }
        }
        function Invoke-PhpPdoOp([string]$op, $evalArgs) {
            if ($op -ceq 'PDORow::__construct') {
                Throw-PhpObject (New-PhpPdoExceptionObject 'You may not create a PDORow manually' 'HY000' $null)
            }
            if ($op -ceq 'PDORow::__destruct') { return $null }
            if ($op.StartsWith('PDORow::', [System.StringComparison]::Ordinal)) {
                $rSelf = $evalArgs[1]
                $cols = if ($rSelf.PSObject.Properties['PdoRowCols']) { $rSelf.PdoRowCols } else { $null }
                switch ($op) {
                    'PDORow::offsetSet' {
                        if ($null -eq $evalArgs[2]) { Throw-PhpError 'Error' 'Cannot append to PDORow offset' }
                        Throw-PhpError 'Error' 'Cannot write to PDORow offset'
                    }
                    'PDORow::offsetUnset' { Throw-PhpError 'Error' 'Cannot unset PDORow offset' }
                    'PDORow::__set' { Throw-PhpError 'Error' 'Cannot write to PDORow property' }
                    'PDORow::__unset' { Throw-PhpError 'Error' 'Cannot unset PDORow property' }
                    { $_ -ceq 'PDORow::offsetExists' -or $_ -ceq 'PDORow::__isset' } {
                        $off = $evalArgs[2]
                        if ($null -eq $cols) { return $false }
                        if ($off -is [int] -or $off -is [long] -or ((Is-PhpStringValue $off) -and (Get-PhpHostText $off) -cmatch '^[0-9]+$')) {
                            $idx = [int](Convert-PhpCast $off 'int')
                            if ($idx -ge 0 -and $idx -lt $cols.Values.Count) { return ($null -ne $cols.Values[$idx]) }
                            return $false
                        }
                        if (Is-PhpStringValue $off) {
                            $sKey = Get-PhpHostText $off
                            for ($ci = 0; $ci -lt $cols.Names.Count; $ci++) {
                                if ($cols.Names[$ci] -ceq $sKey) { return ($null -ne $cols.Values[$ci]) }
                            }
                        }
                        return $false
                    }
                    { $_ -ceq 'PDORow::offsetGet' -or $_ -ceq 'PDORow::__get' } {
                        $off = $evalArgs[2]
                        if ($null -eq $cols) { return $null }
                        if ($off -is [int] -or $off -is [long] -or ((Is-PhpStringValue $off) -and (Get-PhpHostText $off) -cmatch '^[0-9]+$')) {
                            $idx = [int](Convert-PhpCast $off 'int')
                            if ($idx -ge 0 -and $idx -lt $cols.Values.Count) { return $cols.Values[$idx] }
                            return $null
                        }
                        if (Is-PhpStringValue $off) {
                            $sKey = Get-PhpHostText $off
                            for ($ci = 0; $ci -lt $cols.Names.Count; $ci++) {
                                if ($cols.Names[$ci] -ceq $sKey) { return $cols.Values[$ci] }
                            }
                        }
                        return $null
                    }
                }
                return $null
            }
            if ($op -ceq 'PDO::getAvailableDrivers') {
                $arr = New-PhpArray
                Set-PhpArrayItem $arr $null (To-PhpBytes 'sqlite') $true
                return $arr
            }
            if ($op -ceq 'PDO::connect') {
                $calledCls = if (Is-PhpStringValue $evalArgs[1]) { Get-PhpHostText $evalArgs[1] } else { [string]$evalArgs[1] }
                $dsn = if (Is-PhpStringValue $evalArgs[2]) { Get-PhpHostText $evalArgs[2] } else { Get-PhpHostText (ConvertTo-PhpBuiltinBytes $evalArgs[2] 'PDO::connect' 1 'dsn') }
                if ($calledCls -cne 'PDO' -and -not (Test-PhpInstanceOf $calledCls 'Pdo\Sqlite')) {
                    Throw-PhpObject (New-PhpPdoExceptionObject ($calledCls + '::connect() cannot be used for connecting to the "sqlite" driver, either call Pdo\Sqlite::connect() or PDO::connect() instead') '00000' $null)
                }
                $targetCls = if ($calledCls -ceq 'PDO') { 'Pdo\Sqlite' } else { $calledCls }
                $obj = New-PhpObjectUninit $targetCls
                $ctor = Find-OptionalPhpMethod ([string]$obj.Class) '__construct'
                if ($null -ne $ctor -and $ctor.Owner -cne 'PDO') {
                    [void](Invoke-PhpCallable $ctor @($evalArgs[2], $evalArgs[3], $evalArgs[4], $evalArgs[5]) $obj $ctor.Owner)
                } else {
                    Initialize-PhpPdoInstance $obj $dsn $evalArgs[3] $evalArgs[4] $evalArgs[5]
                }
                return $obj
            }
            $self = $evalArgs[1]
            if ($op -ceq 'PDO::__destruct') {
                $pStateD = if ($self.PSObject.Properties['PdoState']) { $self.PdoState } else { $null }
                if ($null -ne $pStateD -and $null -ne $pStateD.Db -and -not $pStateD.Db.Closed) {
                    [string]$dEk = ''; [string]$dEm = ''
                    [void]$pStateD.Db.Close([ref]$dEk, [ref]$dEm)
                }
                return $null
            }
            if ($op -ceq 'PDO::__construct') {
                $dsn = if (Is-PhpStringValue $evalArgs[2]) { Get-PhpHostText $evalArgs[2] } else { Get-PhpHostText (ConvertTo-PhpBuiltinBytes $evalArgs[2] 'PDO::__construct' 1 'dsn') }
                Initialize-PhpPdoInstance $self $dsn $evalArgs[3] $evalArgs[4] $evalArgs[5]
                return $null
            }
            if ($op.StartsWith('PDO::', [System.StringComparison]::Ordinal) -or $op.StartsWith('Pdo\Sqlite::', [System.StringComparison]::Ordinal)) {
                $pState = if ($self.PSObject.Properties['PdoState']) { $self.PdoState } else { $null }
                if ($null -eq $pState -or $null -eq $pState.Db -or $pState.Db.Closed) {
                    Throw-PhpError 'Error' (([string]$self.Class) + ' object is uninitialized')
                }
                $db = $pState.Db
                switch ($op) {
                    'PDO::inTransaction' { return [bool]$db.InTransaction() }
                    'PDO::errorCode' {
                        $sc = [string]$pState.LastSqlState
                        if ([string]::IsNullOrEmpty($sc)) { return $null }
                        return (To-PhpBytes $sc)
                    }
                    'PDO::errorInfo' {
                        return (New-PhpPdoErrorInfoArray $pState.LastSqlState $pState.LastDriverCode $pState.LastDriverMsg)
                    }
                    'PDO::getAttribute' {
                        $attr = [int](Convert-PhpCast $evalArgs[2] 'int')
                        if ($attr -eq 4 -or $attr -eq 5) { Clear-PhpPdoError $pState; return (To-PhpBytes ([AllPhp.Sqlite3Runtime.Sqlite3Db]::LibVersion())) }
                        if ($attr -eq 16) { Clear-PhpPdoError $pState; return (To-PhpBytes 'sqlite') }
                        if ($attr -eq 13) {
                            Clear-PhpPdoError $pState
                            $scArr = New-PhpArray
                            $sInf = $pState.Attributes[13]
                            Set-PhpArrayItem $scArr ([long]0) (To-PhpBytes ([string]$sInf[0])) $false
                            if ($sInf.Count -ge 2 -and $sInf[1].Count -gt 0) {
                                $ca = New-PhpArray
                                foreach ($item in $sInf[1]) { Set-PhpArrayItem $ca $null $item $true }
                                Set-PhpArrayItem $scArr ([long]1) $ca $false
                            }
                            return $scArr
                        }
                        if ($pState.Attributes.ContainsKey($attr)) {
                            Clear-PhpPdoError $pState
                            $av = $pState.Attributes[$attr]
                            if ($av -is [string]) { return (To-PhpBytes $av) }
                            return $av
                        }
                        return $false
                    }
                    'PDO::setAttribute' {
                        $attr = [int](Convert-PhpCast $evalArgs[2] 'int')
                        return [bool](Invoke-PhpPdoSetAttribute $self $pState $attr $evalArgs[3])
                    }
                    'PDO::beginTransaction' {
                        if ($db.InTransaction()) {
                            Throw-PhpObject (New-PhpPdoExceptionObject 'There is already an active transaction' 'HY000')
                        }
                        $tMode = [int]$pState.Attributes[1005]
                        $sqlTx = switch ($tMode) { 1 { 'BEGIN IMMEDIATE' } 2 { 'BEGIN EXCLUSIVE' } default { 'BEGIN' } }
                        $r = $db.Exec([AllPhp.ByteValues.PhpBytes]::FromUtf8($sqlTx).ToArray())
                        if (-not $r.Ok) {
                            $stCode = [AllPhp.Sqlite3Runtime.Sqlite3Db]::MapSqliteErrorToSqlState($r.ErrorCode)
                            return (Invoke-PhpPdoSetError $pState $null $stCode (Get-PhpPdoDriverCode $pState $r) ([string]$r.ErrorMessage) 'PDO::beginTransaction' $true)
                        }
                        Clear-PhpPdoError $pState
                        return $true
                    }
                    'PDO::commit' {
                        if (-not $db.InTransaction()) {
                            Throw-PhpObject (New-PhpPdoExceptionObject 'There is no active transaction' 'HY000')
                        }
                        $r = $db.Exec([AllPhp.ByteValues.PhpBytes]::FromUtf8('COMMIT').ToArray())
                        if (-not $r.Ok) {
                            $stCode = [AllPhp.Sqlite3Runtime.Sqlite3Db]::MapSqliteErrorToSqlState($r.ErrorCode)
                            return (Invoke-PhpPdoSetError $pState $null $stCode (Get-PhpPdoDriverCode $pState $r) ([string]$r.ErrorMessage) 'PDO::commit' $true)
                        }
                        Clear-PhpPdoError $pState
                        return $true
                    }
                    'PDO::rollBack' {
                        if (-not $db.InTransaction()) {
                            Throw-PhpObject (New-PhpPdoExceptionObject 'There is no active transaction' 'HY000')
                        }
                        $r = $db.Exec([AllPhp.ByteValues.PhpBytes]::FromUtf8('ROLLBACK').ToArray())
                        if (-not $r.Ok) {
                            $stCode = [AllPhp.Sqlite3Runtime.Sqlite3Db]::MapSqliteErrorToSqlState($r.ErrorCode)
                            return (Invoke-PhpPdoSetError $pState $null $stCode (Get-PhpPdoDriverCode $pState $r) ([string]$r.ErrorMessage) 'PDO::rollBack' $true)
                        }
                        Clear-PhpPdoError $pState
                        return $true
                    }
                    'PDO::lastInsertId' {
                        return (To-PhpBytes ([string]$db.LastInsertRowID()))
                    }
                    'PDO::quote' {
                        $rawB = Convert-PhpToSqlite3Bytes $evalArgs[2]
                        $nulPos = [Array]::IndexOf($rawB, [byte]0)
                        if ($nulPos -ge 0) {
                            Write-PhpDiagnostic 2 'PDO::quote(): String contains NUL byte'
                            return $false
                        }
                        $len = $rawB.Length
                        $cnt = 0
                        for ($i = 0; $i -lt $len; $i++) { if ($rawB[$i] -eq 0x27) { $cnt++ } }
                        $outB = [byte[]]::new($len + $cnt + 2)
                        $outB[0] = 0x27
                        $j = 1
                        for ($i = 0; $i -lt $len; $i++) {
                            $b = $rawB[$i]
                            $outB[$j++] = $b
                            if ($b -eq 0x27) { $outB[$j++] = 0x27 }
                        }
                        $outB[$j] = 0x27
                        return [AllPhp.ByteValues.PhpBytes]::FromBytes($outB)
                    }
                    'PDO::exec' {
                        $sqlBytes = Convert-PhpToSqlite3Bytes $evalArgs[2]
                        $r = $db.Exec($sqlBytes)
                        Throw-PhpPendingSqlite3CallbackException
                        if (-not $r.Ok) {
                            $stCode = [AllPhp.Sqlite3Runtime.Sqlite3Db]::MapSqliteErrorToSqlState($r.ErrorCode)
                            return (Invoke-PhpPdoSetError $pState $null $stCode (Get-PhpPdoDriverCode $pState $r) ([string]$r.ErrorMessage) 'PDO::exec')
                        }
                        Clear-PhpPdoError $pState
                        return [long]$db.Changes()
                    }
                    'PDO::prepare' {
                        $overrideSC = $null
                        if ($evalArgs.Count -ge 4 -and (Is-PhpArray $evalArgs[3])) {
                            $kSC = To-PhpKey ([long]13)
                            if ($evalArgs[3].Items.Contains($kSC)) {
                                $scVal = $evalArgs[3].Items[$kSC]; if (Is-PhpRefCell $scVal) { $scVal = $scVal.Value }
                                $overrideSC = Resolve-PhpPdoStatementClassSpec $scVal 'PDO::prepare' 'Argument #2 ($options)'
                            }
                        }
                        $sqlBytes = Convert-PhpToSqlite3Bytes $evalArgs[2]
                        $sqlPb = [AllPhp.ByteValues.PhpBytes]::FromBytes($sqlBytes)
                        $r = $db.PreparePdo($sqlBytes)
                        Throw-PhpPendingSqlite3CallbackException
                        if (-not $r.Ok) {
                            $stCode = [AllPhp.Sqlite3Runtime.Sqlite3Db]::MapSqliteErrorToSqlState($r.ErrorCode)
                            return (Invoke-PhpPdoSetError $pState $null $stCode (Get-PhpPdoDriverCode $pState $r) ([string]$r.RawErrorMessage) 'PDO::prepare')
                        }
                        Clear-PhpPdoError $pState
                        $stmtObj = New-PhpPdoStatementObject $self $pState $r.Stmt $sqlPb $overrideSC
                        if ($evalArgs.Count -ge 4 -and (Is-PhpArray $evalArgs[3])) {
                            foreach ($ok in $evalArgs[3].Items.Keys) {
                                $ak = [int](Convert-PhpCast (Get-PhpKeyValue $ok) 'int')
                                $ov = $evalArgs[3].Items[$ok]; if (Is-PhpRefCell $ov) { $ov = $ov.Value }
                                if ($ak -eq 1004) {
                                    $stmtObj.PdoStmtState.ExplainMode = [long](Convert-PhpCast $ov 'int')
                                    if ($null -ne $r.Stmt) { [void]$r.Stmt.SetExplainMode([int]$stmtObj.PdoStmtState.ExplainMode) }
                                }
                            }
                        }
                        return $stmtObj
                    }
                    'PDO::query' {
                        $fmArg = if ($evalArgs.Count -ge 4 -and $null -ne $evalArgs[3]) { [int](Convert-PhpCast $evalArgs[3] 'int') } else { $null }
                        [object[]]$fmArgsArr = @()
                        if ($evalArgs.Count -ge 5 -and (Is-PhpArray $evalArgs[4])) { $fmArgsArr = [object[]]@($evalArgs[4].Items.Values) }
                        $validatedClass = $null
                        $validatedCtorArr = $null
                        if ($null -ne $fmArg) {
                            $fmBase = $fmArg -band 0xFFFF
                            if ($fmBase -notin @(7, 8, 9)) {
                                if ($fmArgsArr.Count -gt 0) {
                                    Throw-PhpError 'TypeError' ('PDO::query() expects exactly 2 arguments for the fetch mode provided, ' + (2 + $fmArgsArr.Count) + ' given')
                                }
                            } elseif ($fmBase -in @(7, 9)) {
                                if ($fmArgsArr.Count -ne 1) {
                                    Throw-PhpError 'ArgumentCountError' ('PDO::query() expects exactly 3 arguments for the fetch mode provided, ' + (2 + $fmArgsArr.Count) + ' given')
                                }
                            } elseif ($fmBase -eq 8) {
                                if ((($fmArg -band 262144) -eq 0) -and $fmArgsArr.Count -lt 1) {
                                    Throw-PhpError 'ArgumentCountError' ('PDO::query() expects at least 3 arguments for the fetch mode provided, ' + (2 + $fmArgsArr.Count) + ' given')
                                }
                                if ($fmArgsArr.Count -gt 2) {
                                    Throw-PhpError 'ArgumentCountError' ('PDO::query() expects at most 4 arguments for the fetch mode provided, ' + (2 + $fmArgsArr.Count) + ' given')
                                }
                                if ((($fmArg -band 262144) -eq 0) -or $fmArgsArr.Count -ge 1) {
                                    if (-not (Is-PhpStringValue $fmArgsArr[0])) {
                                        Throw-PhpError 'TypeError' 'PDO::query(): Argument #3 must be a valid class'
                                    }
                                    $clsReq = (Get-PhpHostText $fmArgsArr[0]).TrimStart('\')
                                    $resClsQ = Resolve-PhpClass $clsReq
                                    if ([string]::IsNullOrEmpty($resClsQ) -or -not $state.Classes.ContainsKey($resClsQ)) {
                                        [void](Invoke-PhpAutoload $clsReq)
                                        $resClsQ = Resolve-PhpClass $clsReq
                                    }
                                    if ([string]::IsNullOrEmpty($resClsQ) -or -not $state.Classes.ContainsKey($resClsQ)) {
                                        Throw-PhpError 'TypeError' 'PDO::query(): Argument #3 must be a valid class'
                                    }
                                    $validatedClass = [string]$state.Classes[$resClsQ].Name
                                    if ($fmArgsArr.Count -ge 2 -and (Is-PhpArray $fmArgsArr[1]) -and $fmArgsArr[1].Items.Count -gt 0) {
                                        if ($null -eq (Find-OptionalPhpMethod $validatedClass '__construct')) {
                                            Throw-PhpError 'ValueError' 'PDO::query(): Argument #4 must be empty when class provided in argument #3 ($classname) does not have a constructor'
                                        }
                                        $validatedCtorArr = $fmArgsArr[1]
                                    }
                                }
                            }
                        }
                        $sqlBytes = Convert-PhpToSqlite3Bytes $evalArgs[2]
                        $sqlPb = [AllPhp.ByteValues.PhpBytes]::FromBytes($sqlBytes)
                        $r = $db.PreparePdo($sqlBytes)
                        Throw-PhpPendingSqlite3CallbackException
                        if (-not $r.Ok) {
                            $stCode = [AllPhp.Sqlite3Runtime.Sqlite3Db]::MapSqliteErrorToSqlState($r.ErrorCode)
                            return (Invoke-PhpPdoSetError $pState $null $stCode (Get-PhpPdoDriverCode $pState $r) ([string]$r.RawErrorMessage) 'PDO::query')
                        }
                        $stmtObj = New-PhpPdoStatementObject $self $pState $r.Stmt $sqlPb
                        $sState = $stmtObj.PdoStmtState
                        if ($null -ne $r.Stmt) {
                            [int]$aff = 0
                            $er = $r.Stmt.ExecutePdo([ref]$aff)
                            Throw-PhpPendingSqlite3CallbackException
                            if (-not $er.Ok) {
                                $stCode = [AllPhp.Sqlite3Runtime.Sqlite3Db]::MapSqliteErrorToSqlState($er.ErrorCode)
                                return (Invoke-PhpPdoSetError $pState $sState $stCode (Get-PhpPdoDriverCode $pState $er) ([string]$er.RawErrorMessage) 'PDO::query')
                            }
                            $sState.LastRowCount = [long]$aff
                        }
                        $sState.Executed = $true
                        $sState.Eof = $false
                        Clear-PhpPdoError $pState $sState
                        if ($null -ne $fmArg) {
                            $sState.DefaultFetchMode = $fmArg
                            $sState.FetchArgs = $fmArgsArr
                        }
                        return $stmtObj
                    }
                    { $_ -ceq 'PDO::sqliteCreateFunction' -or $_ -ceq 'Pdo\Sqlite::createFunction' } {
                        if ($_ -ceq 'PDO::sqliteCreateFunction') {
                            Write-PhpDiagnostic 8192 'Method PDO::sqliteCreateFunction() is deprecated since 8.5, use Pdo\Sqlite::createFunction() instead'
                        }
                        $cbInfo = Assert-PhpPdoCallable $evalArgs[3] $_ 2 'callback'
                        Ensure-PhpSqlite3CallbackDelegates
                        $fnName = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $evalArgs[2] $_ 1 'function_name')
                        if ([string]::IsNullOrEmpty($fnName)) { return $false }
                        $argCnt = if ($evalArgs.Count -ge 5 -and $null -ne $evalArgs[4]) { [int](Convert-PhpCast $evalArgs[4] 'int') } else { -1 }
                        $fl = if ($evalArgs.Count -ge 6 -and $null -ne $evalArgs[5]) { [int](Convert-PhpCast $evalArgs[5] 'int') } else { 0 }
                        [int]$cbId = 0
                        $rc = $db.CreateFunction($fnName, $argCnt, $fl, [ref]$cbId)
                        if ($rc -ne 0) { return $false }
                        if (-not $state.ContainsKey('Sqlite3Callbacks') -or $null -eq $state['Sqlite3Callbacks']) { $state['Sqlite3Callbacks'] = @{} }
                        $state['Sqlite3Callbacks'][$cbId] = [pscustomobject]@{ Kind = 'udf'; Fn = $cbInfo.Callable; CallerScope = $cbInfo.CallerScope }
                        return $true
                    }
                    { $_ -ceq 'PDO::sqliteCreateAggregate' -or $_ -ceq 'Pdo\Sqlite::createAggregate' } {
                        if ($_ -ceq 'PDO::sqliteCreateAggregate') {
                            Write-PhpDiagnostic 8192 'Method PDO::sqliteCreateAggregate() is deprecated since 8.5, use Pdo\Sqlite::createAggregate() instead'
                        }
                        $stepInfo = Assert-PhpPdoCallable $evalArgs[3] $_ 2 'step'
                        $finInfo = Assert-PhpPdoCallable $evalArgs[4] $_ 3 'finalize'
                        Ensure-PhpSqlite3CallbackDelegates
                        $fnName = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $evalArgs[2] $_ 1 'name')
                        if ([string]::IsNullOrEmpty($fnName)) { return $false }
                        $argCnt = if ($evalArgs.Count -ge 6 -and $null -ne $evalArgs[5]) { [int](Convert-PhpCast $evalArgs[5] 'int') } else { -1 }
                        [int]$cbId = 0
                        $rc = $db.CreateAggregate($fnName, $argCnt, [ref]$cbId)
                        if ($rc -ne 0) { return $false }
                        if (-not $state.ContainsKey('Sqlite3Callbacks') -or $null -eq $state['Sqlite3Callbacks']) { $state['Sqlite3Callbacks'] = @{} }
                        $state['Sqlite3Callbacks'][$cbId] = [pscustomobject]@{ Kind = 'agg'; StepFn = $stepInfo.Callable; FinalFn = $finInfo.Callable; CallerScope = $stepInfo.CallerScope }
                        return $true
                    }
                    { $_ -ceq 'PDO::sqliteCreateCollation' -or $_ -ceq 'Pdo\Sqlite::createCollation' } {
                        if ($_ -ceq 'PDO::sqliteCreateCollation') {
                            Write-PhpDiagnostic 8192 'Method PDO::sqliteCreateCollation() is deprecated since 8.5, use Pdo\Sqlite::createCollation() instead'
                        }
                        $colInfo = Assert-PhpPdoCallable $evalArgs[3] $_ 2 'callback'
                        Ensure-PhpSqlite3CallbackDelegates
                        $colName = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $evalArgs[2] $_ 1 'name')
                        if ([string]::IsNullOrEmpty($colName)) { return $false }
                        [int]$cbId = 0
                        $rc = $db.CreateCollation($colName, [ref]$cbId)
                        if ($rc -ne 0) { return $false }
                        if (-not $state.ContainsKey('Sqlite3Callbacks') -or $null -eq $state['Sqlite3Callbacks']) { $state['Sqlite3Callbacks'] = @{} }
                        $state['Sqlite3Callbacks'][$cbId] = [pscustomobject]@{ Kind = 'pdo_collation'; Fn = $colInfo.Callable; CallerScope = $colInfo.CallerScope }
                        return $true
                    }
                    { $_ -ceq 'PDO::sqliteOpenBlob' -or $_ -ceq 'Pdo\Sqlite::openBlob' } {
                        if ($_ -ceq 'PDO::sqliteOpenBlob') {
                            Write-PhpDiagnostic 8192 'Method PDO::sqliteOpenBlob() is deprecated since 8.5, use Pdo\Sqlite::openBlob() instead'
                        }
                        $tbl = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $evalArgs[2] $_ 1 'table')
                        $col = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $evalArgs[3] $_ 2 'column')
                        $rowid = [long](Convert-PhpCast $evalArgs[4] 'int')
                        $dbName = if ($evalArgs.Count -ge 6 -and $null -ne $evalArgs[5]) { Get-PhpHostText (ConvertTo-PhpBuiltinBytes $evalArgs[5] $_ 4 'dbname') } else { 'main' }
                        $fl = if ($evalArgs.Count -ge 7 -and $null -ne $evalArgs[6]) { [int](Convert-PhpCast $evalArgs[6] 'int') } else { 1 }
                        $rw = (($fl -band 2) -ne 0)
                        $r = $db.OpenBlob($tbl, $col, $rowid, $dbName, $rw)
                        if (-not $r.Ok) {
                            return (Invoke-PhpPdoSetError $pState $null 'HY000' ([long]$r.ErrorCode) ([string]$r.ErrorMessage) $_)
                        }
                        return (New-PhpSqlite3BlobStreamResource $r.Blob $(if ($rw) { 'r+b' } else { 'rb' }))
                    }
                    'Pdo\Sqlite::loadExtension' {
                        $extDir = if ($state.Ini.ContainsKey('sqlite3.extension_dir')) { [string]$state.Ini['sqlite3.extension_dir'] } else { '' }
                        $libName = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $evalArgs[2] 'Pdo\Sqlite::loadExtension' 1 'name')
                        $rawExtPath = if ([string]::IsNullOrEmpty($extDir)) { $libName } else { [System.IO.Path]::Combine($extDir, $libName) }
                        $libPath = Resolve-PhpFilesystemPath $rawExtPath $false
                        $r = $db.LoadExtension($libPath)
                        if (-not $r.Ok) {
                            Throw-PhpObject (New-PhpPdoExceptionObject ('Unable to load extension "' + $libName + '"') 'HY000' $null)
                        }
                        return $true
                    }
                    'Pdo\Sqlite::setAuthorizer' {
                        Ensure-PhpSqlite3CallbackDelegates
                        $cb = $evalArgs[2]
                        [int]$cbId = 0
                        $obActive = ($state.Ini.ContainsKey('open_basedir') -and -not [string]::IsNullOrEmpty([string]$state.Ini['open_basedir']))
                        if ($null -eq $cb) {
                            if ($obActive) {
                                $rc = $db.SetAuthorizer($true, [ref]$cbId)
                                if ($rc -ne 0) { return $false }
                                if (-not $state.ContainsKey('Sqlite3Callbacks') -or $null -eq $state['Sqlite3Callbacks']) { $state['Sqlite3Callbacks'] = @{} }
                                $state['Sqlite3Callbacks'][$cbId] = [pscustomobject]@{ Kind = 'auth'; Fn = $null }
                                return $true
                            }
                            return ($db.SetAuthorizer($false, [ref]$cbId) -eq 0)
                        }
                        $rc = $db.SetAuthorizer($true, [ref]$cbId)
                        if ($rc -ne 0) { return $false }
                        if (-not $state.ContainsKey('Sqlite3Callbacks') -or $null -eq $state['Sqlite3Callbacks']) { $state['Sqlite3Callbacks'] = @{} }
                        $state['Sqlite3Callbacks'][$cbId] = [pscustomobject]@{ Kind = 'auth'; Fn = $cb }
                        return $true
                    }
                }
                return $false
            }
            if ($op.StartsWith('PDOStatement::', [System.StringComparison]::Ordinal)) {
                $sState = if ($self.PSObject.Properties['PdoStmtState']) { $self.PdoStmtState } else { $null }
                if ($null -eq $sState) {
                    Throw-PhpError 'Error' (([string]$self.Class) + ' object is uninitialized')
                }
                $st = $sState.Stmt
                $pState = $sState.DbState
                switch ($op) {
                    'PDOStatement::errorCode' {
                        $sc = [string]$sState.LastSqlState
                        if ([string]::IsNullOrEmpty($sc)) { return $null }
                        return (To-PhpBytes $sc)
                    }
                    'PDOStatement::errorInfo' {
                        return (New-PhpPdoErrorInfoArray $sState.LastSqlState $sState.LastDriverCode $sState.LastDriverMsg)
                    }
                    'PDOStatement::columnCount' {
                        if ($null -eq $st -or $st.Closed) { return [long]0 }
                        return [long]$st.ColumnCount()
                    }
                    'PDOStatement::rowCount' { return [long]$sState.LastRowCount }
                    'PDOStatement::closeCursor' {
                        $sState.Executed = $false
                        $sState.Eof = $false
                        if ($null -eq $st -or $st.Closed) { return $true }
                        return [bool]$st.CloseCursorPdo()
                    }
                    'PDOStatement::getAttribute' {
                        $attr = [int](Convert-PhpCast $evalArgs[2] 'int')
                        if ($attr -eq 1001) { return $(if ($null -ne $st) { [bool]$st.ReadOnly() } else { $true }) }
                        if ($attr -eq 1003) { return $(if ($null -ne $st) { [bool]$st.Busy() } else { $false }) }
                        if ($attr -eq 1004) { return $(if ($null -ne $st) { [long]$st.ExplainMode() } else { [long]$sState.ExplainMode }) }
                        return $false
                    }
                    'PDOStatement::setAttribute' {
                        $attr = [int](Convert-PhpCast $evalArgs[2] 'int')
                        $val = $evalArgs[3]
                        if ($attr -eq 1004) {
                            if ($val -is [AllPhp.ByteValues.PhpBytes] -or $val -is [string] -or (Is-PhpObject $val) -or (Is-PhpArray $val)) {
                                Throw-PhpError 'TypeError' ('PDOStatement::setAttribute(): Value for Pdo\Sqlite::ATTR_EXPLAIN_STATEMENT must be of type int, ' + (Get-PhpBuiltinTypeName $val) + ' given')
                            }
                            $m = [int](Convert-PhpCast $val 'int')
                            if ($m -notin @(0, 1, 2)) {
                                Throw-PhpError 'ValueError' 'PDOStatement::setAttribute(): Value for Pdo\Sqlite::ATTR_EXPLAIN_STATEMENT must be one of Pdo\Sqlite::EXPLAIN_MODE_PREPARED, Pdo\Sqlite::EXPLAIN_MODE_EXPLAIN, or Pdo\Sqlite::EXPLAIN_MODE_EXPLAIN_QUERY_PLAN'
                            }
                            $sState.ExplainMode = [long]$m
                            if ($null -ne $st -and -not $st.Closed) { return ($st.SetExplainMode($m) -eq 0) }
                            return $true
                        }
                        return $false
                    }
                    'PDOStatement::getColumnMeta' {
                        $col = [int](Convert-PhpCast $evalArgs[2] 'int')
                        if ($null -eq $st -or $st.Closed -or -not $sState.Executed) { return $false }
                        $cc = $st.ColumnCount()
                        if ($col -lt 0 -or $col -ge $cc) { return $false }
                        $meta = New-PhpArray
                        $dt = $st.ColumnDeclTypeAt($col)
                        $nm = $st.ColumnNameAt($col)
                        $tbl = $st.ColumnTableAt($col)
                        $pdoType = 0
                        $nativeType = 'null'
                        if ($st.CurrentColTypes -and $col -lt $st.CurrentColTypes.Length) {
                            switch ($st.CurrentColTypes[$col]) {
                                1 { $nativeType = 'integer'; $pdoType = 1 }
                                2 { $nativeType = 'double'; $pdoType = 2 }
                                3 { $nativeType = 'string'; $pdoType = 2 }
                                4 { $nativeType = 'blob'; $pdoType = 3 }
                                5 { $nativeType = 'null'; $pdoType = 0 }
                            }
                        }
                        Set-PhpArrayItem $meta 'native_type' (To-PhpBytes $nativeType) $false
                        Set-PhpArrayItem $meta 'pdo_type' ([long]$pdoType) $false
                        Set-PhpArrayItem $meta 'flags' (New-PhpArray) $false
                        if (-not [string]::IsNullOrEmpty($tbl)) { Set-PhpArrayItem $meta 'table' (To-PhpBytes $tbl) $false }
                        if (-not [string]::IsNullOrEmpty($dt)) { Set-PhpArrayItem $meta 'sqlite:decl_type' (To-PhpBytes $dt) $false }
                        Set-PhpArrayItem $meta 'name' (To-PhpBytes $nm) $false
                        Set-PhpArrayItem $meta 'len' ([long]-1) $false
                        Set-PhpArrayItem $meta 'precision' ([long]0) $false
                        return $meta
                    }
                    'PDOStatement::bindParam' {
                        if ($null -eq $st -or $st.Closed) { return $false }
                        $idx = Resolve-PhpSqlite3ParamIndex $st $evalArgs[2] 'PDOStatement::bindParam'
                        if ($idx -lt 1 -or $idx -gt $st.ParamCount) {
                            return (Invoke-PhpPdoSetError $pState $sState 'HY093' $null 'parameter was not defined' 'PDOStatement::bindParam')
                        }
                        $rawParam = $evalArgs[2]
                        $paramTxt = if (Is-PhpStringValue $rawParam) { Get-PhpHostText $rawParam } elseif ($rawParam -is [int] -or $rawParam -is [long]) { [string]$rawParam } else { '' }
                        $nameKey = if ($paramTxt.StartsWith(':', [System.StringComparison]::Ordinal)) { $paramTxt } else { '' }
                        $bType = [long](Convert-PhpCast $evalArgs[3] 'int')
                        $varCell = if ($state.Vars.ContainsKey('var') -and (Is-PhpRefCell $state.Vars['var'])) { $state.Vars['var'] } else { $null }
                        $sState.BoundParams[$idx] = [pscustomobject]@{ RefCell = $varCell; ValueSnapshot = $evalArgs[4]; Type = $bType; NameKey = $nameKey; PositionIndex = ($idx - 1) }
                        return $true
                    }
                    'PDOStatement::bindValue' {
                        if ($null -eq $st -or $st.Closed) { return $false }
                        $idx = Resolve-PhpSqlite3ParamIndex $st $evalArgs[2] 'PDOStatement::bindValue'
                        if ($idx -lt 1 -or $idx -gt $st.ParamCount) {
                            return (Invoke-PhpPdoSetError $pState $sState 'HY093' $null 'parameter was not defined' 'PDOStatement::bindValue')
                        }
                        $rawParam = $evalArgs[2]
                        $paramTxt = if (Is-PhpStringValue $rawParam) { Get-PhpHostText $rawParam } elseif ($rawParam -is [int] -or $rawParam -is [long]) { [string]$rawParam } else { '' }
                        $nameKey = if ($paramTxt.StartsWith(':', [System.StringComparison]::Ordinal)) { $paramTxt } else { '' }
                        $bType = [long](Convert-PhpCast $evalArgs[4] 'int')
                        $sState.BoundParams[$idx] = [pscustomobject]@{ RefCell = $null; ValueSnapshot = $evalArgs[3]; Type = $bType; NameKey = $nameKey; PositionIndex = ($idx - 1) }
                        return $true
                    }
                    'PDOStatement::bindColumn' {
                        $colArg = $evalArgs[2]
                        $bType = [long](Convert-PhpCast $evalArgs[3] 'int')
                        $varCell = if ($state.Vars.ContainsKey('var') -and (Is-PhpRefCell $state.Vars['var'])) { $state.Vars['var'] } else { $null }
                        $isNum = ($colArg -is [int] -or $colArg -is [long])
                        $cKey = if ($isNum) { [string]([int]$colArg) } else { Get-PhpHostText $colArg }
                        if (-not $isNum -and $null -ne $st -and -not $st.Closed) {
                            $cc = $st.ColumnCount()
                            if ($cc -gt 0) {
                                $foundCol = $false
                                for ($ci = 0; $ci -lt $cc; $ci++) {
                                    $cnm = Format-PhpPdoColName ([string]$st.ColumnNameAt($ci)) $pState $st $ci
                                    if ($cnm -ceq $cKey -or ([string]$st.ColumnNameAt($ci)) -ceq $cKey) { $foundCol = $true; break }
                                }
                                if (-not $foundCol) {
                                    return (Invoke-PhpPdoSetError $pState $sState 'HY000' $null ("Did not find column name '" + $cKey + "' in the defined columns; it will not be bound") 'PDOStatement::bindColumn')
                                }
                            }
                        }
                        $sState.BoundColumns[$cKey] = [pscustomobject]@{ ColKey = $cKey; IsNumeric = $isNum; RefCell = $varCell; Type = $bType }
                        return $true
                    }
                    'PDOStatement::setFetchMode' {
                        if ($sState.InFetch) {
                            Throw-PhpError 'Error' 'Cannot change default fetch mode while fetching'
                        }
                        $rawM = [int](Convert-PhpCast $evalArgs[2] 'int')
                        $baseM = $rawM -band 0xFFFF
                        $knownFlags = (65536 -bor 131072 -bor 262144 -bor 524288 -bor 1048576)
                        $unknownFlags = ($rawM -band (-bnot $knownFlags)) -band (-bnot 0xFFFF)
                        if ((($baseM -gt 12 -and $baseM -ne 16) -or $baseM -lt 0 -or $unknownFlags -ne 0)) {
                            Throw-PhpError 'ValueError' 'PDOStatement::setFetchMode(): Argument #1 ($mode) must be a bitmask of PDO::FETCH_* constants'
                        }
                        if ($baseM -eq 10) {
                            Throw-PhpError 'ValueError' 'PDOStatement::setFetchMode(): Argument #1 ($mode) PDO::FETCH_FUNC can only be used with PDOStatement::fetchAll()'
                        }
                        if ((($rawM -band (262144 -bor 524288 -bor 1048576)) -ne 0) -and $baseM -ne 8 -and $baseM -ne 16) {
                            Throw-PhpError 'ValueError' 'PDOStatement::setFetchMode(): Argument #1 ($mode) cannot use PDO::FETCH_CLASSTYPE, PDO::FETCH_PROPS_LATE, or PDO::FETCH_SERIALIZE fetch flags with a fetch mode other than PDO::FETCH_CLASS'
                        }
                        [object[]]$fArgsNew = @()
                        if ($evalArgs.Count -ge 4 -and (Is-PhpArray $evalArgs[3])) { $fArgsNew = [object[]]@($evalArgs[3].Items.Values) }
                        if ($baseM -in @(7, 9) -and $fArgsNew.Count -ne 1) {
                            Throw-PhpError 'ArgumentCountError' ('PDOStatement::setFetchMode() expects exactly 2 arguments for the fetch mode provided, ' + (1 + $fArgsNew.Count) + ' given')
                        }
                        if ($baseM -eq 8 -and (($rawM -band 262144) -eq 0)) {
                            if ($fArgsNew.Count -lt 1) {
                                Throw-PhpError 'ArgumentCountError' ('PDOStatement::setFetchMode() expects at least 2 arguments for the fetch mode provided, ' + (1 + $fArgsNew.Count) + ' given')
                            }
                            if (-not (Is-PhpStringValue $fArgsNew[0])) {
                                Throw-PhpError 'TypeError' 'PDOStatement::setFetchMode(): Argument #2 must be a valid class'
                            }
                            $clsReqS = (Get-PhpHostText $fArgsNew[0]).TrimStart('\')
                            $resClsS = Resolve-PhpClass $clsReqS
                            if ([string]::IsNullOrEmpty($resClsS) -or -not $state.Classes.ContainsKey($resClsS)) {
                                [void](Invoke-PhpAutoload $clsReqS)
                                $resClsS = Resolve-PhpClass $clsReqS
                            }
                            if ([string]::IsNullOrEmpty($resClsS) -or -not $state.Classes.ContainsKey($resClsS)) {
                                Throw-PhpError 'TypeError' 'PDOStatement::setFetchMode(): Argument #2 must be a valid class'
                            }
                            $canonClsS = [string]$state.Classes[$resClsS].Name
                            if ($fArgsNew.Count -ge 2 -and (Is-PhpArray $fArgsNew[1]) -and $fArgsNew[1].Items.Count -gt 0) {
                                if ($null -eq (Find-OptionalPhpMethod $canonClsS '__construct')) {
                                    Throw-PhpError 'ValueError' 'PDOStatement::setFetchMode(): Argument #3 must be empty when class provided in argument #2 ($class) does not have a constructor'
                                }
                            }
                        }
                        $sState.DefaultFetchMode = $rawM
                        $sState.FetchArgs = $fArgsNew
                        return $true
                    }
                    'PDOStatement::execute' {
                        if ($null -eq $st) { $sState.Executed = $true; $sState.Eof = $false; return $true }
                        if ($st.Closed -or $pState.Db.Closed) { return $false }
                        $sState.Executed = $false
                        $sState.Eof = $false
                        [void]$st.CloseCursorPdo()
                        if ($evalArgs.Count -ge 3 -and (Is-PhpArray $evalArgs[2])) {
                            [void]$st.ClearBindings()
                            $pArr = $evalArgs[2]
                            foreach ($pk in $pArr.Items.Keys) {
                                $pv = $pArr.Items[$pk]; if (Is-PhpRefCell $pv) { $pv = $pv.Value }
                                $pkRaw = Get-PhpKeyValue $pk
                                $pIdx = if ($pkRaw -is [long] -or $pkRaw -is [int]) { [int]$pkRaw + 1 } else { Resolve-PhpSqlite3ParamIndex $st (Get-PhpHostText $pkRaw) 'PDOStatement::execute' }
                                if ($pIdx -lt 1 -or $pIdx -gt $st.ParamCount) {
                                    return (Invoke-PhpPdoSetError $pState $sState 'HY093' $null 'parameter was not defined' 'PDOStatement::execute')
                                }
                                $sv = Convert-PhpPdoParamToSqlite3Val $pv 2
                                [void]$st.BindVal($pIdx, $sv)
                            }
                        } else {
                            Sync-PhpPdoBoundParams $sState
                        }
                        [int]$aff = 0
                        $er = $st.ExecutePdo([ref]$aff)
                        Throw-PhpPendingSqlite3CallbackException
                        if (-not $er.Ok) {
                            $stCode = [AllPhp.Sqlite3Runtime.Sqlite3Db]::MapSqliteErrorToSqlState($er.ErrorCode)
                            return (Invoke-PhpPdoSetError $pState $sState $stCode (Get-PhpPdoDriverCode $pState $er) ([string]$er.RawErrorMessage) 'PDOStatement::execute')
                        }
                        $sState.LastRowCount = [long]$aff
                        $sState.Executed = $true
                        $sState.Eof = $false
                        Clear-PhpPdoError $pState $sState
                        return $true
                    }
                    'PDOStatement::fetch' {
                        if ($null -eq $st -or $st.Closed -or -not $sState.Executed -or $sState.Eof) { return $false }
                        $mode = if ($evalArgs.Count -ge 3 -and $null -ne $evalArgs[2]) { [int](Convert-PhpCast $evalArgs[2] 'int') } else { 0 }
                        $row = $st.StepRowPdo()
                        Throw-PhpPendingSqlite3CallbackException
                        if ($row.IsError) {
                            $stCode = [AllPhp.Sqlite3Runtime.Sqlite3Db]::MapSqliteErrorToSqlState($row.ErrorCode)
                            return (Invoke-PhpPdoSetError $pState $sState $stCode (Get-PhpPdoDriverCode $pState $row) ([string]$row.RawErrorMessage) 'PDOStatement::fetch')
                        }
                        if (-not $row.HasRow) { $sState.Eof = $true; return $false }
                        $sState.InFetch = $true
                        try {
                            return (Build-PhpPdoRowValue $self $sState $row $mode $null)
                        } finally {
                            $sState.InFetch = $false
                        }
                    }
                    'PDOStatement::fetchColumn' {
                        $colIdx = if ($evalArgs.Count -ge 3 -and $null -ne $evalArgs[2]) { [int](Convert-PhpCast $evalArgs[2] 'int') } else { 0 }
                        if ($colIdx -lt 0) {
                            Throw-PhpError 'ValueError' 'Column index must be greater than or equal to 0'
                        }
                        if ($null -eq $st -or $st.Closed -or -not $sState.Executed -or $sState.Eof) { return $false }
                        $ccFC = $st.ColumnCount()
                        if ($colIdx -ge $ccFC) {
                            Throw-PhpError 'ValueError' 'Invalid column index'
                        }
                        $row = $st.StepRowPdo()
                        Throw-PhpPendingSqlite3CallbackException
                        if ($row.IsError) {
                            $stCode = [AllPhp.Sqlite3Runtime.Sqlite3Db]::MapSqliteErrorToSqlState($row.ErrorCode)
                            return (Invoke-PhpPdoSetError $pState $sState $stCode (Get-PhpPdoDriverCode $pState $row) ([string]$row.RawErrorMessage) 'PDOStatement::fetchColumn')
                        }
                        if (-not $row.HasRow) { $sState.Eof = $true; return $false }
                        $sState.InFetch = $true
                        try {
                            return (Build-PhpPdoRowValue $self $sState $row 7 ([object[]]@([long]$colIdx)))
                        } finally {
                            $sState.InFetch = $false
                        }
                    }
                    'PDOStatement::fetchObject' {
                        $cls = 'stdClass'
                        if ($evalArgs.Count -ge 3 -and $null -ne $evalArgs[2]) {
                            $cls = if (Is-PhpStringValue $evalArgs[2]) { Get-PhpHostText $evalArgs[2] } else { Get-PhpHostText (ConvertTo-PhpBuiltinBytes $evalArgs[2] 'PDOStatement::fetchObject' 1 'class') }
                        }
                        $clsTrim = $cls.TrimStart('\')
                        $resClsObj = if ([string]::IsNullOrEmpty($clsTrim)) { '' } else { Resolve-PhpClass $clsTrim }
                        if ([string]::IsNullOrEmpty($resClsObj) -or -not $state.Classes.ContainsKey($resClsObj)) {
                            [void](Invoke-PhpAutoload $clsTrim)
                            $resClsObj = Resolve-PhpClass $clsTrim
                        }
                        if ([string]::IsNullOrEmpty($resClsObj) -or -not $state.Classes.ContainsKey($resClsObj)) {
                            Throw-PhpError 'TypeError' ('PDOStatement::fetchObject(): Argument #1 ($class) must be a valid class, ' + $clsTrim + ' given')
                        }
                        $cArgs = if ($evalArgs.Count -ge 4 -and (Is-PhpArray $evalArgs[3])) { $evalArgs[3] } else { (New-PhpArray) }
                        if ($cArgs.Items.Count -gt 0 -and $null -eq (Find-OptionalPhpMethod ([string]$state.Classes[$resClsObj].Name) '__construct')) {
                            Throw-PhpError 'ValueError' 'PDOStatement::fetchObject(): Argument #2 ($constructorArgs) must be empty when class provided in argument #1 ($class) does not have a constructor'
                        }
                        if ($null -eq $st -or $st.Closed -or -not $sState.Executed -or $sState.Eof) { return $false }
                        $row = $st.StepRowPdo()
                        Throw-PhpPendingSqlite3CallbackException
                        if ($row.IsError) {
                            $stCode = [AllPhp.Sqlite3Runtime.Sqlite3Db]::MapSqliteErrorToSqlState($row.ErrorCode)
                            return (Invoke-PhpPdoSetError $pState $sState $stCode (Get-PhpPdoDriverCode $pState $row) ([string]$row.RawErrorMessage) 'PDOStatement::fetchObject')
                        }
                        if (-not $row.HasRow) { $sState.Eof = $true; return $false }
                        $sState.InFetch = $true
                        try {
                            return (Build-PhpPdoRowValue $self $sState $row 8 ([object[]]@([string]$state.Classes[$resClsObj].Name, $cArgs)))
                        } finally {
                            $sState.InFetch = $false
                        }
                    }
                    'PDOStatement::fetchAll' {
                        $outArr = New-PhpArray
                        if ($null -eq $st -or $st.Closed -or -not $sState.Executed -or $sState.Eof) { return $outArr }
                        $rawMode = if ($evalArgs.Count -ge 3 -and $null -ne $evalArgs[2]) { [int](Convert-PhpCast $evalArgs[2] 'int') } else { 0 }
                        [object[]]$expArgs = @()
                        if ($evalArgs.Count -ge 4 -and (Is-PhpArray $evalArgs[3])) { $expArgs = [object[]]@($evalArgs[3].Items.Values) }
                        $explicitBase = ($rawMode -band 0xFFFF)
                        $effMode = if ($explicitBase -ne 0) { $rawMode } elseif ($null -ne $sState.DefaultFetchMode) { [int]$sState.DefaultFetchMode -bor ($rawMode -band 0xFFFF0000) } else { [int]$pState.Attributes[19] -bor ($rawMode -band 0xFFFF0000) }
                        $baseMode = $effMode -band 0xFFFF
                        $hasClasstype = (($effMode -band 262144) -ne 0)
                        [object[]]$stmtFArgs = @()
                        if ($null -ne $sState.FetchArgs) {
                            if ($sState.FetchArgs -is [System.Array]) { $stmtFArgs = [object[]]$sState.FetchArgs }
                            else { $stmtFArgs = [object[]]@($sState.FetchArgs) }
                        }
                        [object[]]$useArgs = @()
                        if ($expArgs.Length -gt 0) { $useArgs = $expArgs }
                        elseif ($explicitBase -eq 0 -and $stmtFArgs.Length -gt 0) { $useArgs = $stmtFArgs }
                        if (($effMode -band 524288) -ne 0) {
                            Write-PhpDiagnostic 8192 'PDOStatement::fetchAll(): The PDO::FETCH_SERIALIZE mode is deprecated'
                        }
                        if ($baseMode -eq 8 -and -not $hasClasstype -and $useArgs.Length -lt 1) {
                            if ($explicitBase -eq 8) {
                                $useArgs = [object[]]@('stdClass')
                            } else {
                                [void](Invoke-PhpPdoSetError $pState $sState 'HY000' $null 'No fetch class specified' 'PDOStatement::fetchAll')
                                return $outArr
                            }
                        }
                        if ($baseMode -eq 8 -and -not $hasClasstype -and $useArgs.Length -ge 1) {
                            if (-not (Is-PhpStringValue $useArgs[0])) {
                                Throw-PhpError 'TypeError' 'PDOStatement::fetchAll(): Argument #2 must be a valid class'
                            }
                            $fcReq = (Get-PhpHostText $useArgs[0]).TrimStart('\')
                            $fcRes = Resolve-PhpClass $fcReq
                            if ([string]::IsNullOrEmpty($fcRes) -or -not $state.Classes.ContainsKey($fcRes)) {
                                [void](Invoke-PhpAutoload $fcReq)
                                $fcRes = Resolve-PhpClass $fcReq
                            }
                            if ([string]::IsNullOrEmpty($fcRes) -or -not $state.Classes.ContainsKey($fcRes)) {
                                Throw-PhpError 'TypeError' 'PDOStatement::fetchAll(): Argument #2 must be a valid class'
                            }
                            $fcCanon = [string]$state.Classes[$fcRes].Name
                            if ($useArgs.Length -ge 2 -and (Is-PhpArray $useArgs[1]) -and $useArgs[1].Items.Count -gt 0) {
                                if ($null -eq (Find-OptionalPhpMethod $fcCanon '__construct')) {
                                    Throw-PhpError 'ValueError' 'PDOStatement::fetchAll(): Argument #3 must be empty when class provided in argument #2 ($class) does not have a constructor'
                                }
                            }
                        }
                        if ($baseMode -eq 10) {
                            if ($useArgs.Length -lt 1) {
                                [void](Invoke-PhpPdoSetError $pState $sState 'HY000' $null 'No fetch function specified' 'PDOStatement::fetchAll')
                                return $outArr
                            }
                            if ($null -eq $useArgs[0]) {
                                Throw-PhpError 'TypeError' 'PDOStatement::fetchAll(): Argument #2 must be a callable, null given'
                            }
                            try {
                                $cbCheck = Assert-PhpPdoCallable $useArgs[0] 'PDOStatement::fetchAll' 2 'callback'
                            } catch {
                                $thCb = Get-PhpThrown $_
                                if ($null -ne $thCb -and $thCb.PSObject.Properties['Props'] -and $thCb.Props.ContainsKey('message')) {
                                    Remove-PhpCaughtThrown $_
                                    $cbMsg = Get-PhpHostText $thCb.Props['message']
                                    $cbPfx = 'PDOStatement::fetchAll(): Argument #2 ($callback) must be a valid callback, '
                                    $cbReason = if ($cbMsg.StartsWith($cbPfx, [System.StringComparison]::Ordinal)) { $cbMsg.Substring($cbPfx.Length) } else { $cbMsg }
                                    Throw-PhpError 'TypeError' $cbReason
                                }
                                throw
                            }
                            [object[]]$restU = @()
                            if ($useArgs.Length -gt 1) { $restU = [object[]]@($useArgs[1..($useArgs.Length - 1)]) }
                            [object[]]$newUse = [object[]]@($cbCheck.Callable) + $restU
                            $useArgs = $newUse
                        }
                        $hasUnique = (($effMode -band 131072) -ne 0)
                        $hasGroup = ((($effMode -band 65536) -ne 0) -and -not $hasUnique)
                        $sState.InFetch = $true
                        try {
                            while ($true) {
                                $row = $st.StepRowPdo()
                                Throw-PhpPendingSqlite3CallbackException
                                if ($row.IsError) {
                                    $stCode = [AllPhp.Sqlite3Runtime.Sqlite3Db]::MapSqliteErrorToSqlState($row.ErrorCode)
                                    [void](Invoke-PhpPdoSetError $pState $sState $stCode (Get-PhpPdoDriverCode $pState $row) ([string]$row.RawErrorMessage) 'PDOStatement::fetchAll')
                                    break
                                }
                                if (-not $row.HasRow) { $sState.Eof = $true; break }
                                if ($baseMode -eq 12) {
                                    $k0 = Convert-PhpPdoCellValue $row.Values[0] $pState
                                    $v1 = Convert-PhpPdoCellValue $row.Values[1] $pState
                                    Set-PhpArrayItem $outArr $k0 $v1 $false
                                    continue
                                }
                                if (($hasGroup -or $hasUnique) -and $baseMode -eq 8 -and $hasClasstype) {
                                    $clsRaw0 = Convert-PhpPdoCellValue $row.Values[0] $pState
                                    $clsFallback = if ($useArgs.Length -ge 1 -and (Is-PhpStringValue $useArgs[0])) { Get-PhpHostText $useArgs[0] } else { 'stdClass' }
                                    $clsPick = $clsFallback
                                    if ($null -ne $clsRaw0) {
                                        $cPickRaw = (Get-PhpHostText $clsRaw0).TrimStart('\')
                                        $cPickRes = if ([string]::IsNullOrEmpty($cPickRaw)) { '' } else { Resolve-PhpClass $cPickRaw }
                                        if ([string]::IsNullOrEmpty($cPickRes) -or -not $state.Classes.ContainsKey($cPickRes)) {
                                            [void](Invoke-PhpAutoload $cPickRaw)
                                            $cPickRes = Resolve-PhpClass $cPickRaw
                                        }
                                        if (-not [string]::IsNullOrEmpty($cPickRes) -and $state.Classes.ContainsKey($cPickRes)) {
                                            $clsPick = [string]$state.Classes[$cPickRes].Name
                                        }
                                    }
                                    $gKeyRaw = if ($row.Values.Count -ge 2) { Convert-PhpPdoCellValue $row.Values[1] $pState } else { $null }
                                    [object[]]$ctVals = @()
                                    if ($row.Values.Length -gt 2) { $ctVals = [object[]]@($row.Values[2..($row.Values.Length - 1)]) }
                                    [string[]]$ctCols = @()
                                    if ($row.ColNames.Length -gt 2) { $ctCols = [string[]]@($row.ColNames[2..($row.ColNames.Length - 1)]) }
                                    $subRowCT = [pscustomobject]@{
                                        HasRow = $true; IsError = $false
                                        Values = $ctVals
                                        ColNames = $ctCols
                                    }
                                    [object[]]$ctArgs = [object[]]@($clsPick)
                                    if ($useArgs.Length -ge 2) { $ctArgs = [object[]]@($clsPick, $useArgs[1]) }
                                    $valItemCT = Build-PhpPdoRowValue $self $sState $subRowCT ($effMode -band -bnot (65536 -bor 131072 -bor 262144)) $ctArgs
                                    $pkObjCT = To-PhpKey $gKeyRaw
                                    if ($hasUnique) {
                                        $outArr.Items[$pkObjCT] = $valItemCT
                                    } else {
                                        if (-not $outArr.Items.Contains($pkObjCT)) {
                                            $outArr.Items[$pkObjCT] = New-PhpArray
                                        }
                                        Set-PhpArrayItem $outArr.Items[$pkObjCT] $null $valItemCT $true
                                    }
                                    continue
                                }
                                if ($hasGroup -or $hasUnique) {
                                    $gKeyRaw = Convert-PhpPdoCellValue $row.Values[0] $pState
                                    [object[]]$subVals = @()
                                    if ($row.Values.Length -gt 1) { $subVals = [object[]]@($row.Values[1..($row.Values.Length - 1)]) }
                                    [string[]]$subCols = @()
                                    if ($row.ColNames.Length -gt 1) { $subCols = [string[]]@($row.ColNames[1..($row.ColNames.Length - 1)]) }
                                    $subRow = [pscustomobject]@{
                                        HasRow = $true; IsError = $false
                                        Values = $subVals
                                        ColNames = $subCols
                                    }
                                    $valItem = if ($baseMode -eq 7) {
                                        if ($useArgs.Length -gt 0) {
                                            $colPick = [int](Convert-PhpCast $useArgs[0] 'int')
                                            if ($colPick -ge 0 -and $colPick -lt $row.Values.Count) { Convert-PhpPdoCellValue $row.Values[$colPick] $pState }
                                            elseif ($subRow.Values.Count -gt 0) { Convert-PhpPdoCellValue $subRow.Values[0] $pState }
                                            else { $null }
                                        } elseif ($subRow.Values.Count -gt 0) {
                                            Convert-PhpPdoCellValue $subRow.Values[0] $pState
                                        } else { $null }
                                    } else {
                                        Build-PhpPdoRowValue $self $sState $subRow ($effMode -band -bnot 196608) $useArgs
                                    }
                                    $pkObj = To-PhpKey $gKeyRaw
                                    if ($hasUnique) {
                                        $outArr.Items[$pkObj] = $valItem
                                    } else {
                                        if (-not $outArr.Items.Contains($pkObj)) {
                                            $outArr.Items[$pkObj] = New-PhpArray
                                        }
                                        Set-PhpArrayItem $outArr.Items[$pkObj] $null $valItem $true
                                    }
                                    continue
                                }
                                $built = Build-PhpPdoRowValue $self $sState $row $effMode $useArgs
                                Set-PhpArrayItem $outArr $null $built $true
                            }
                        } finally {
                            $sState.InFetch = $false
                        }
                        return $outArr
                    }
                    'PDOStatement::debugDumpParams' {
                        $q = if ($self.Props.ContainsKey('queryString')) { Get-PhpHostText $self.Props['queryString'] } else { '' }
                        $cnt = $sState.BoundParams.Count
                        $sbD = [System.Text.StringBuilder]::new()
                        [void]$sbD.Append("SQL: [$($q.Length)] $q`n")
                        [void]$sbD.Append("Params:  $cnt`n")
                        foreach ($bk in ($sState.BoundParams.Keys | Sort-Object)) {
                            $bp = $sState.BoundParams[$bk]
                            $posIdx = if ($bp.PSObject.Properties['PositionIndex']) { [int]$bp.PositionIndex } else { ([int]$bk - 1) }
                            $nk = if ($bp.PSObject.Properties['NameKey']) { [string]$bp.NameKey } else { '' }
                            if (-not [string]::IsNullOrEmpty($nk)) {
                                [void]$sbD.Append("Key: Name: [$($nk.Length)] $nk`n")
                                [void]$sbD.Append("paramno=-1`n")
                                [void]$sbD.Append("name=[$($nk.Length)] `"$nk`"`n")
                            } else {
                                [void]$sbD.Append("Key: Position #${posIdx}:`n")
                                [void]$sbD.Append("paramno=$posIdx`n")
                                [void]$sbD.Append("name=[0] `"`"`n")
                            }
                            [void]$sbD.Append("is_param=1`n")
                            [void]$sbD.Append("param_type=$([int]$bp.Type)`n")
                        }
                        Write-PhpBytes (To-PhpBytes ($sbD.ToString()))
                        return $null
                    }
                }
                return $false
            }
            if ($op.StartsWith('PDOStatementIterator::', [System.StringComparison]::Ordinal)) {
                if ($op -ceq 'PDOStatementIterator::__construct') {
                    $itSt = [pscustomobject]@{
                        StmtObj = $evalArgs[2]
                        Primed = $false
                        Valid = $false
                        Index = [long]0
                        Current = $null
                    }
                    $self | Add-Member -NotePropertyName PdoIterState -NotePropertyValue $itSt -Force
                    return $null
                }
                $it = $self.PdoIterState
                switch ($op) {
                    'PDOStatementIterator::rewind' {
                        if (-not $it.Primed) {
                            $it.Primed = $true
                            $rv = Invoke-PhpMethod $it.StmtObj 'fetch' @()
                            if ($rv -eq $false) { $it.Valid = $false; $it.Current = $null }
                            else { $it.Valid = $true; $it.Current = $rv; $it.Index = [long]0 }
                        }
                        return $null
                    }
                    'PDOStatementIterator::valid' {
                        if (-not $it.Primed) {
                            $it.Primed = $true
                            $rv = Invoke-PhpMethod $it.StmtObj 'fetch' @()
                            if ($rv -eq $false) { $it.Valid = $false; $it.Current = $null }
                            else { $it.Valid = $true; $it.Current = $rv; $it.Index = [long]0 }
                        }
                        return [bool]$it.Valid
                    }
                    'PDOStatementIterator::current' { return $it.Current }
                    'PDOStatementIterator::key' { return [long]$it.Index }
                    'PDOStatementIterator::next' {
                        if ($it.Primed -and -not $it.Valid) { return $null }
                        $rv = Invoke-PhpMethod $it.StmtObj 'fetch' @()
                        if ($rv -eq $false) { $it.Valid = $false; $it.Current = $null }
                        else { $it.Valid = $true; $it.Current = $rv; $it.Index++ }
                        return $null
                    }
                }
                return $null
            }
            return $false
        }
        function Invoke-PhpInternalDispatch($argExprs) {
            $evalArgs = [System.Collections.Generic.List[object]]::new()
            foreach ($expr in $argExprs) {
                [void]$evalArgs.Add((Invoke-PhpExpr $expr))
            }
            $savedDispLine = $state.Line
            $savedDispScript = $state.ScriptName
            $restoredCallerSite = $false
            if ([object]::ReferenceEquals($state.ActiveSourceUnit, $state.InternalSourceUnit) -and $state.CallStack.Count -gt 0) {
                $callerFr = $state.CallStack[$state.CallStack.Count - 1]
                if ($callerFr.PSObject.Properties['SourcePath'] -and -not [string]::IsNullOrEmpty([string]$callerFr.SourcePath)) {
                    $state.ScriptName = [string]$callerFr.SourcePath
                    $state.Line = [long]$callerFr.Line
                    $restoredCallerSite = $true
                }
            }
            try {
            $op = Get-PhpHostText $evalArgs[0]
            $self = if ($evalArgs.Count -ge 2) { $evalArgs[1] } else { $null }
            switch ($op) {
                'Generator::current' {
                    Invoke-PhpGeneratorAction $self 'prime'
                    $eff = Get-PhpGeneratorEffectiveState $self
                    if (-not $eff.Valid) { return $null }
                    return (Copy-PhpValue $eff.Value)
                }
                'Generator::key' {
                    Invoke-PhpGeneratorAction $self 'prime'
                    $eff = Get-PhpGeneratorEffectiveState $self
                    if (-not $eff.Valid) { return $null }
                    return (Copy-PhpValue $eff.Key)
                }
                'Generator::valid' {
                    Invoke-PhpGeneratorAction $self 'prime'
                    $eff = Get-PhpGeneratorEffectiveState $self
                    return [bool]$eff.Valid
                }
                'Generator::rewind' {
                    $gs = $self.GeneratorState
                    if ([bool]$gs.Running) { Throw-PhpError 'Error' 'Cannot resume an already running generator' }
                    if (-not $gs.Started) {
                        Invoke-PhpGeneratorAction $self 'prime'
                        return $null
                    }
                    if ([bool]$gs.HasAdvanced -or $gs.TargetStep -gt 0 -or [bool]$gs.Finished) {
                        Throw-PhpError 'Exception' 'Cannot rewind a generator that was already run'
                    }
                    return $null
                }
                'Generator::next' {
                    $gs = $self.GeneratorState
                    if ([bool]$gs.Running) { Throw-PhpError 'Error' 'Cannot resume an already running generator' }
                    Invoke-PhpGeneratorAction $self 'next'
                    return $null
                }
                'Generator::send' {
                    $gs = $self.GeneratorState
                    if ([bool]$gs.Running) { Throw-PhpError 'Error' 'Cannot resume an already running generator' }
                    $sentVal = if ($evalArgs.Count -ge 3) { $evalArgs[2] } else { $null }
                    Invoke-PhpGeneratorAction $self 'send' $sentVal
                    $eff = Get-PhpGeneratorEffectiveState $self
                    if (-not $eff.Valid) { return $null }
                    return (Copy-PhpValue $eff.Value)
                }
                'Generator::throw' {
                    $gs = $self.GeneratorState
                    if ([bool]$gs.Running) { Throw-PhpError 'Error' 'Cannot resume an already running generator' }
                    Invoke-PhpGeneratorAction $self 'throw' $evalArgs[2]
                    $eff = Get-PhpGeneratorEffectiveState $self
                    if (-not $eff.Valid) { return $null }
                    return (Copy-PhpValue $eff.Value)
                }
                'Generator::getReturn' {
                    $gs = $self.GeneratorState
                    if ([bool]$gs.Running) { Throw-PhpError 'Error' 'Cannot resume an already running generator' }
                    Invoke-PhpGeneratorAction $self 'get_return'
                    if (-not $gs.Finished -or -not $gs.Returned) {
                        Throw-PhpError 'Exception' 'Cannot get return value of a generator that hasn''t returned'
                    }
                    return (Copy-PhpValue $gs.ReturnValue)
                }
                'ReflectionNamedType::getName' {
                    return (To-PhpBytes $self.TypeInfo.Name)
                }
                'ReflectionNamedType::allowsNull' {
                    return [bool]$self.TypeInfo.AllowsNull
                }
                'ReflectionNamedType::isBuiltin' {
                    return [bool]$self.TypeInfo.IsBuiltin
                }
                'ReflectionNamedType::__toString' {
                    return (To-PhpBytes $self.TypeInfo.Raw)
                }
                'ReflectionCompositeType::getTypes' {
                    $arr = New-PhpArray
                    foreach ($st in @($self.TypeInfo.SubTypes)) {
                        Set-PhpArrayItem $arr $null $st $true
                    }
                    return $arr
                }
                'WeakReference::__construct' {
                    Throw-PhpError 'Error' 'Direct instantiation of WeakReference is not allowed, use WeakReference::create instead'
                }
                'WeakReference::create' {
                    $targetObj = $evalArgs[1]
                    if (Is-PhpRefCell $targetObj) { $targetObj = $targetObj.Value }
                    if ($null -ne $targetObj -and $targetObj.PSObject.Properties['PhpType'] -and $targetObj.PhpType -in @('closure','first_class_callable')) {
                        $hid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($targetObj)
                        if ($state.WeakRefSingletons.ContainsKey($hid)) {
                            return $state.WeakRefSingletons[$hid]
                        }
                        $wr = [pscustomobject]@{
                            PhpType = 'object'; Id = (New-PhpObjectId); Class = 'WeakReference'
                            Props = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                            PrivateProps = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                            WeakTarget = $targetObj
                        }
                        if (-not $state.ParsingInternalPrelude) {
                            [void]$state.TrackedObjects.Add($wr)
                            $state['HasDestructibleTracked'] = $true
                        }
                        $state.WeakRefSingletons[$hid] = $wr
                        return $wr
                    }
                    if (-not (Is-PhpObject $targetObj)) {
                        Throw-PhpError 'TypeError' ('WeakReference::create(): Argument #1 ($object) must be of type object, ' + (Get-PhpStrictUnionActualType $targetObj) + ' given')
                    }
                    $hid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($targetObj)
                    if ($state.WeakRefSingletons.ContainsKey($hid)) {
                        return $state.WeakRefSingletons[$hid]
                    }
                    $wr = [pscustomobject]@{
                        PhpType = 'object'; Id = (New-PhpObjectId); Class = 'WeakReference'
                        Props = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                        PrivateProps = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                        WeakTarget = $targetObj
                    }
                    if (-not $state.ParsingInternalPrelude) {
                        [void]$state.TrackedObjects.Add($wr)
                        $state['HasDestructibleTracked'] = $true
                    }
                    $state.WeakRefSingletons[$hid] = $wr
                    return $wr
                }
                'WeakReference::get' {
                    if ($self.PSObject.Properties['WeakTarget']) { return $self.WeakTarget }
                    return $null
                }
                'WeakMap::__construct' {
                    if ($self.PSObject.Properties['WeakEntries']) {
                        Throw-PhpError 'Error' 'Cannot reinitialize WeakMap'
                    }
                    $entries = [System.Collections.Generic.List[object]]::new()
                    $self | Add-Member -NotePropertyName WeakEntries -NotePropertyValue $entries -Force
                    [void]$state.ActiveWeakMaps.Add($self)
                    $state['HasDestructibleTracked'] = $true
                    return $null
                }
                'WeakMap::offsetExists' {
                    $kObj = $evalArgs[2]
                    if (Is-PhpRefCell $kObj) { $kObj = $kObj.Value }
                    $isClosureObj = ($null -ne $kObj -and $kObj.PSObject.Properties['PhpType'] -and $kObj.PhpType -in @('closure','first_class_callable'))
                    if (-not (Is-PhpObject $kObj) -and -not $isClosureObj) {
                        Throw-PhpError 'TypeError' 'WeakMap key must be an object'
                    }
                    foreach ($we in $self.WeakEntries) {
                        if ([object]::ReferenceEquals($we.KeyObj, $kObj)) { return $true }
                    }
                    return $false
                }
                'WeakMap::offsetGet' {
                    $kObj = $evalArgs[2]
                    if (Is-PhpRefCell $kObj) { $kObj = $kObj.Value }
                    $isClosureObj = ($null -ne $kObj -and $kObj.PSObject.Properties['PhpType'] -and $kObj.PhpType -in @('closure','first_class_callable'))
                    if (-not (Is-PhpObject $kObj) -and -not $isClosureObj) {
                        Throw-PhpError 'TypeError' 'WeakMap key must be an object'
                    }
                    foreach ($we in $self.WeakEntries) {
                        if ([object]::ReferenceEquals($we.KeyObj, $kObj)) { return $we.ValueCell }
                    }
                    if ($state.ContainsKey('WeakMapAutoVivify') -and [bool]$state['WeakMapAutoVivify']) {
                        $newCell = [pscustomobject]@{ PhpType = 'refcell'; Value = $null }
                        [void]$self.WeakEntries.Add([pscustomobject]@{ KeyObj = $kObj; ValueCell = $newCell })
                        return $newCell
                    }
                    $clsDisp = if ($isClosureObj) { 'Closure' } else { Format-PhpClassDisplayName ([string]$kObj.Class) }
                    $kId = if ($kObj.PSObject.Properties['Id']) { $kObj.Id } else { 0 }
                    Throw-PhpError 'Error' ('Object ' + $clsDisp + '#' + $kId + ' not contained in WeakMap')
                }
                'WeakMap::offsetSet' {
                    $kObj = $evalArgs[2]
                    if (Is-PhpRefCell $kObj) { $kObj = $kObj.Value }
                    if ($null -eq $kObj -and $evalArgs.Count -ge 3) {
                        # Note: $map[] = 1 passes $null as key unless caught earlier, or explicit $map[null] = 1 passes $null (not an object).
                    }
                    $isClosureObj = ($null -ne $kObj -and $kObj.PSObject.Properties['PhpType'] -and $kObj.PhpType -in @('closure','first_class_callable'))
                    if (-not (Is-PhpObject $kObj) -and -not $isClosureObj) {
                        Throw-PhpError 'TypeError' 'WeakMap key must be an object'
                    }
                    $newVal = if ($evalArgs.Count -ge 4) { $evalArgs[3] } else { $null }
                    if (Is-PhpRefCell $newVal) { $newVal = $newVal.Value }
                    $copiedNew = Copy-PhpValue $newVal
                    foreach ($we in $self.WeakEntries) {
                        if ([object]::ReferenceEquals($we.KeyObj, $kObj)) {
                            $oldHeld = $we.ValueCell.Value
                            $we.ValueCell.Value = $copiedNew
                            if ($null -ne $oldHeld -and $state.TrackedObjects.Count -gt 0) {
                                Reclaim-PhpUnreachableObjects $self $kObj
                            }
                            return $null
                        }
                    }
                    $cell = [pscustomobject]@{ PhpType = 'refcell'; Value = $copiedNew }
                    [void]$self.WeakEntries.Add([pscustomobject]@{ KeyObj = $kObj; ValueCell = $cell })
                    return $null
                }
                'WeakMap::offsetUnset' {
                    $kObj = $evalArgs[2]
                    if (Is-PhpRefCell $kObj) { $kObj = $kObj.Value }
                    $isClosureObj = ($null -ne $kObj -and $kObj.PSObject.Properties['PhpType'] -and $kObj.PhpType -in @('closure','first_class_callable'))
                    if (-not (Is-PhpObject $kObj) -and -not $isClosureObj) {
                        Throw-PhpError 'TypeError' 'WeakMap key must be an object'
                    }
                    for ($wi = 0; $wi -lt $self.WeakEntries.Count; $wi++) {
                        if ([object]::ReferenceEquals($self.WeakEntries[$wi].KeyObj, $kObj)) {
                            $oldHeld = $self.WeakEntries[$wi].ValueCell.Value
                            $self.WeakEntries.RemoveAt($wi)
                            if ($null -ne $oldHeld -and $state.TrackedObjects.Count -gt 0) {
                                Reclaim-PhpUnreachableObjects $self $kObj
                            }
                            break
                        }
                    }
                    return $null
                }
                'WeakMap::count' {
                    return [long]$self.WeakEntries.Count
                }
                'WeakMap::getIterator' {
                    $firstKey = $null
                    $firstCell = $null
                    if ($self.WeakEntries.Count -gt 0) {
                        $firstEntry = $self.WeakEntries[0]
                        $firstKey = $firstEntry.KeyObj
                        $firstCell = $firstEntry.ValueCell
                    }
                    $it = [pscustomobject]@{
                        PhpType = 'object'; Id = (New-PhpObjectId); Class = 'WeakMapIterator'
                        Props = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                        TargetMap = $self
                        Position = 0
                        CurrentKey = $firstKey
                        CurrentCell = $firstCell
                    }
                    if (-not $state.ParsingInternalPrelude) { [void]$state.TrackedObjects.Add($it) }
                    return $it
                }
                'WeakMapIterator::rewind' {
                    $self.Position = 0
                    if ($self.TargetMap.WeakEntries.Count -gt 0) {
                        $e = $self.TargetMap.WeakEntries[0]
                        $self.CurrentKey = $e.KeyObj
                        $self.CurrentCell = $e.ValueCell
                    } else {
                        $self.CurrentKey = $null
                        $self.CurrentCell = $null
                    }
                    return $null
                }
                'WeakMapIterator::valid' {
                    return ($null -ne $self.CurrentKey)
                }
                'WeakMapIterator::current' {
                    if ($null -eq $self.CurrentKey) {
                        return $null
                    }
                    return $self.CurrentCell
                }
                'WeakMapIterator::key' {
                    if ($null -eq $self.CurrentKey) {
                        return $null
                    }
                    return $self.CurrentKey
                }
                'WeakMapIterator::next' {
                    $entries = $self.TargetMap.WeakEntries
                    if ($null -ne $self.CurrentKey) {
                        $curIdx = -1
                        for ($i = 0; $i -lt $entries.Count; $i++) {
                            if ([object]::ReferenceEquals($entries[$i].KeyObj, $self.CurrentKey)) { $curIdx = $i; break }
                        }
                        if ($curIdx -ge 0) { $self.Position = $curIdx + 1 }
                    }
                    if ($self.Position -lt $entries.Count) {
                        $e = $entries[$self.Position]
                        $self.CurrentKey = $e.KeyObj
                        $self.CurrentCell = $e.ValueCell
                    } else {
                        $self.CurrentKey = $null
                        $self.CurrentCell = $null
                    }
                    return $null
                }
                'ReflectionAttribute::getName' {
                    return (To-PhpBytes ([string]$self.AttrNode.Name))
                }
                'ReflectionAttribute::getTarget' {
                    $tk = if ($self.PSObject.Properties['TargetKind']) { [string]$self.TargetKind } else { '' }
                    return (Get-PhpAttributeTargetBit $tk)
                }
                'ReflectionAttribute::isRepeated' {
                    return [bool]($self.PSObject.Properties['IsRepeated'] -and [bool]$self.IsRepeated)
                }
                'ReflectionAttribute::__toString' {
                    $aName = [string]$self.AttrNode.Name
                    $aArgs = if ($self.AttrNode.PSObject.Properties['Args'] -and $null -ne $self.AttrNode.Args) { @($self.AttrNode.Args) } else { @() }
                    $sbAttr = [System.Text.StringBuilder]::new()
                    [void]$sbAttr.Append("Attribute [ " + $aName + " ] {`n")
                    [void]$sbAttr.Append("  - Arguments [" + $aArgs.Count + "] {`n")
                    $prevAttrExp = ($state.ContainsKey('AstExportInAttribute') -and [bool]$state['AstExportInAttribute'])
                    $prevRefAttrExp = ($state.ContainsKey('AstExportInReflectionAttribute') -and [bool]$state['AstExportInReflectionAttribute'])
                    $prevAttrTargetCall = if ($state.ContainsKey('AstExportTargetCallable')) { [string]$state['AstExportTargetCallable'] } else { '' }
                    $state['AstExportInAttribute'] = $true
                    $state['AstExportInReflectionAttribute'] = $true
                    $state['AstExportTargetCallable'] = if ($self.PSObject.Properties['TargetCallableName']) { [string]$self.TargetCallableName } else { '' }
                    try {
                        for ($ai = 0; $ai -lt $aArgs.Count; $ai++) {
                            $aa = $aArgs[$ai]
                            $argDisp = if ($aa.PSObject.Properties['Kind'] -and $aa.Kind -ceq 'named_argument') {
                                [string]$aa.Name + ': ' + (Format-PhpAstExpression $aa.Expr)
                            } elseif ($aa.PSObject.Properties['Kind'] -and $aa.Kind -ceq 'spread_argument') {
                                '...' + (Format-PhpAstExpression $aa.Expr)
                            } else {
                                Format-PhpAstExpression $aa
                            }
                            [void]$sbAttr.Append("    Argument #" + $ai + " [ " + $argDisp + " ]`n")
                        }
                    } finally {
                        $state['AstExportInAttribute'] = $prevAttrExp
                        $state['AstExportInReflectionAttribute'] = $prevRefAttrExp
                        $state['AstExportTargetCallable'] = $prevAttrTargetCall
                    }
                    [void]$sbAttr.Append("  }`n}`n")
                    return (To-PhpBytes $sbAttr.ToString())
                }
                'ReflectionAttribute::getArguments' {
                    $arr = New-PhpArray
                    $oldAttrScope = $state.ClassContext
                    $oldAttrProp = $state.CurrentPropertyName
                    $oldAttrCallable = $state.CurrentCallable
                    $prevAttrConst = ($state.ContainsKey('InConstExpr') -and [bool]$state['InConstExpr'])
                    if ($self.PSObject.Properties['ScopeClass'] -and -not [string]::IsNullOrEmpty([string]$self.ScopeClass)) {
                        $state.ClassContext = [string]$self.ScopeClass
                    }
                    if ($self.PSObject.Properties['PropertyName'] -and -not [string]::IsNullOrEmpty([string]$self.PropertyName)) {
                        $state.CurrentPropertyName = [string]$self.PropertyName
                    }
                    $state.CurrentCallable = if ($self.PSObject.Properties['TargetCallableName']) { [string]$self.TargetCallableName } else { '' }
                    $state['InConstExpr'] = $true
                    try {
                        foreach ($a in @($self.AttrNode.Args)) {
                            if ($a.Kind -ceq 'named_argument') {
                                Set-PhpArrayItem $arr $a.Name (Invoke-PhpExpr $a.Expr) $false
                            } else {
                                Set-PhpArrayItem $arr $null (Invoke-PhpExpr $a) $true
                            }
                        }
                    } finally {
                        $state.ClassContext = $oldAttrScope
                        $state.CurrentPropertyName = $oldAttrProp
                        $state.CurrentCallable = $oldAttrCallable
                        $state['InConstExpr'] = $prevAttrConst
                    }
                    return $arr
                }
                'ReflectionAttribute::newInstance' {
                    $className = ([string]$self.AttrNode.Name).TrimStart('\')
                    if ($phpPreludeTriggers.Contains($className)) { Ensure-PhpPrelude }
                    if ($className -ine 'stdClass' -and -not $state.Classes.ContainsKey($className)) {
                        [void](Invoke-PhpAutoload $className)
                    }
                    if ($state.Interfaces.ContainsKey($className) -or $state.Traits.ContainsKey($className) -or -not $state.Classes.ContainsKey($className)) {
                        Throw-PhpError 'Error' ('Attribute class "' + $className + '" not found')
                    }
                    $resolvedAttrClass = [string]$state.Classes[$className].Name
                    $hasAttrDecl = $false
                    $allowedFlags = [long]127
                    $flagsExplicit = $false
                    $flagsRawVal = $null
                    if ($state.Classes[$resolvedAttrClass].PSObject.Properties['Attributes']) {
                        foreach ($ca in @($state.Classes[$resolvedAttrClass].Attributes)) {
                            if (Test-PhpNameEqual ([string]$ca.Name).TrimStart('\') 'Attribute') {
                                $hasAttrDecl = $true
                                $oldValScope = $state.ClassContext
                                $state.ClassContext = $resolvedAttrClass
                                try {
                                    $caIdx = 0
                                    foreach ($caArg in @($ca.Args)) {
                                        if ($null -ne $caArg -and $caArg.PSObject.Properties['Kind'] -and $caArg.Kind -ceq 'named_argument') {
                                            if ($caArg.Name -ceq 'flags' -or $caIdx -eq 0) {
                                                $flagsRawVal = Invoke-PhpExpr $caArg.Expr
                                                $flagsExplicit = $true
                                            }
                                            $caIdx++
                                        } else {
                                            $evCa = Invoke-PhpExpr $caArg
                                            if ($caIdx -eq 0) {
                                                $flagsRawVal = $evCa
                                                $flagsExplicit = $true
                                            }
                                            $caIdx++
                                        }
                                    }
                                } finally {
                                    $state.ClassContext = $oldValScope
                                }
                                break
                            }
                        }
                    }
                    if (-not $hasAttrDecl) {
                        Throw-PhpError 'Error' ('Attempting to use non-attribute class "' + (Format-PhpClassDisplayName $resolvedAttrClass) + '" as attribute')
                    }
                    if ($flagsExplicit) {
                        if ($flagsRawVal -isnot [long] -and $flagsRawVal -isnot [int]) {
                            Throw-PhpError 'TypeError' ('Attribute::__construct(): Argument #1 ($flags) must be of type int, ' + (Get-PhpBuiltinTypeName $flagsRawVal) + ' given')
                        }
                        $allowedFlags = [long]$flagsRawVal
                        if ($allowedFlags -lt 0 -or ($allowedFlags -band (-bnot [long]255)) -ne 0 -or ($allowedFlags -band [long]127) -eq 0) {
                            Throw-PhpError 'Error' 'Invalid attribute flags specified'
                        }
                    }
                    $tKind = if ($self.PSObject.Properties['TargetKind']) { [string]$self.TargetKind } else { '' }
                    if ($tKind.Length -gt 0) {
                        $tBit = Get-PhpAttributeTargetBit $tKind
                        if ($tBit -ne 0 -and (($allowedFlags -band $tBit) -eq 0)) {
                            $tLabel = Format-PhpAttributeTargetLabel $tKind
                            $allowedStr = Format-PhpAttributeAllowedTargets $allowedFlags
                            Throw-PhpError 'Error' ('Attribute "' + (Format-PhpClassDisplayName $resolvedAttrClass) + '" cannot target ' + $tLabel + ' (allowed targets: ' + $allowedStr + ')')
                        }
                    }
                    if ($self.PSObject.Properties['IsRepeated'] -and [bool]$self.IsRepeated -and (($allowedFlags -band [long]128) -eq 0)) {
                        Throw-PhpError 'Error' ('Attribute "' + (Format-PhpClassDisplayName $resolvedAttrClass) + '" must not be repeated')
                    }
                    $dSubKind = if ($self.PSObject.Properties['DeclSubKind']) { [string]$self.DeclSubKind } else { '' }
                    $dName = if ($self.PSObject.Properties['DeclName']) { [string]$self.DeclName } else { '' }
                    Invoke-PhpBuiltinAttributeSpecialCheck $resolvedAttrClass $tKind $dSubKind $dName $false ([long]$state.Line)
                    $oldAttrScope = $state.ClassContext
                    $oldAttrNewProp = $state.CurrentPropertyName
                    $oldAttrNewCallable = $state.CurrentCallable
                    $prevAttrNewConst = ($state.ContainsKey('InConstExpr') -and [bool]$state['InConstExpr'])
                    $attrFile = if ($self.AttrNode.PSObject.Properties['StrictSourceUnit'] -and $null -ne $self.AttrNode.StrictSourceUnit) { [string]$self.AttrNode.StrictSourceUnit.SourcePath } elseif ($self.AttrNode.PSObject.Properties['File'] -and -not [string]::IsNullOrEmpty([string]$self.AttrNode.File)) { [string]$self.AttrNode.File } else { [string]$state.ScriptName }
                    $attrStrict = if ($self.AttrNode.PSObject.Properties['StrictSourceUnit'] -and $null -ne $self.AttrNode.StrictSourceUnit) { [bool]$self.AttrNode.StrictSourceUnit.StrictTypes } else { ($self.AttrNode.PSObject.Properties['StrictTypes'] -and [bool]$self.AttrNode.StrictTypes) }
                    $attrUnit = New-PhpSourceUnit $attrStrict $attrFile
                    $savedAttrFileCtx = Enter-PhpSourceUnitContext $attrUnit
                    $savedAttrScript = [string]$state.ScriptName
                    $savedAttrLine = [long]$state.Line
                    $state.ScriptName = $attrFile
                    if ($self.AttrNode.PSObject.Properties['Line'] -and $null -ne $self.AttrNode.Line) {
                        $state.Line = [long]$self.AttrNode.Line
                    }
                    if ($self.PSObject.Properties['ScopeClass'] -and -not [string]::IsNullOrEmpty([string]$self.ScopeClass)) {
                        $state.ClassContext = [string]$self.ScopeClass
                    } else {
                        $state.ClassContext = ''
                    }
                    if ($self.PSObject.Properties['PropertyName'] -and -not [string]::IsNullOrEmpty([string]$self.PropertyName)) {
                        $state.CurrentPropertyName = [string]$self.PropertyName
                    }
                    $state.CurrentCallable = if ($self.PSObject.Properties['TargetCallableName']) { [string]$self.TargetCallableName } else { '' }
                    $state['InConstExpr'] = $true
                    try {
                        return (Invoke-PhpExpr ([pscustomobject]@{
                            Kind = 'new'
                            Name = $resolvedAttrClass
                            Args = @($self.AttrNode.Args)
                        }))
                    } finally {
                        if ($null -ne $savedAttrFileCtx) { Exit-PhpSourceUnitContext $savedAttrFileCtx }
                        $state.ScriptName = $savedAttrScript
                        $state.Line = $savedAttrLine
                        $state.ClassContext = $oldAttrScope
                        $state.CurrentPropertyName = $oldAttrNewProp
                        $state.CurrentCallable = $oldAttrNewCallable
                        $state['InConstExpr'] = $prevAttrNewConst
                    }
                }
                'ReflectionClass::__construct' {
                    $target = $evalArgs[2]
                    $className = ''
                    if ($null -ne $target -and $target -is [pscustomobject] -and $target.PSObject.Properties['PhpType'] -and $target.PhpType -in @('closure','first_class_callable')) {
                        $className = 'Closure'
                        if ($self.Class -ieq 'ReflectionObject' -or (Test-PhpInstanceOf $self.Class 'ReflectionObject')) {
                            $self | Add-Member -NotePropertyName TargetObject -NotePropertyValue $target -Force
                        }
                    } elseif (Is-PhpObject $target) {
                        $className = [string]$target.Class
                        if ($self.Class -ieq 'ReflectionObject' -or (Test-PhpInstanceOf $self.Class 'ReflectionObject')) {
                            $self | Add-Member -NotePropertyName TargetObject -NotePropertyValue $target -Force
                        }
                    }
                    elseif (Is-PhpStringValue $target) { $className = (Get-PhpHostText $target).TrimStart('\') }
                    else { Throw-PhpError 'TypeError' 'ReflectionClass::__construct(): Argument #1 ($objectOrClass) must be of type object|string' }
                    if ($phpPreludeTriggers.Contains($className)) { Ensure-PhpPrelude }
                    if ($className -ine 'stdClass' -and -not $state.Classes.ContainsKey($className) -and -not $state.Interfaces.ContainsKey($className) -and -not $state.Traits.ContainsKey($className) -and -not $state.UnlinkedClasses.ContainsKey($className)) {
                        [void](Invoke-PhpAutoload $className)
                    }
                    $resolved = $className
                    if ($state.Classes.ContainsKey($className)) { $resolved = [string]$state.Classes[$className].Name }
                    elseif ($state.Interfaces.ContainsKey($className)) { $resolved = [string]$state.Interfaces[$className].Name }
                    elseif ($state.Traits.ContainsKey($className)) { $resolved = [string]$state.Traits[$className].Name }
                    elseif ($className -ieq 'stdClass') { $resolved = 'stdClass' }
                    else { Throw-PhpError 'ReflectionException' ('Class "' + $className + '" does not exist') }
                    $self.Props['name'] = To-PhpBytes $resolved
                    $self | Add-Member -NotePropertyName TargetClass -NotePropertyValue $resolved -Force
                    return $null
                }
                'ReflectionClass::isInternal' {
                    $c = [string]$self.TargetClass
                    if ($c -ieq 'stdClass') { return $true }
                    if ($state.Classes.ContainsKey($c) -and $state.Classes[$c].PSObject.Properties['IsInternalPrelude'] -and [bool]$state.Classes[$c].IsInternalPrelude) { return $true }
                    if ($state.Interfaces.ContainsKey($c) -and $state.Interfaces[$c].PSObject.Properties['IsInternalPrelude'] -and [bool]$state.Interfaces[$c].IsInternalPrelude) { return $true }
                    return $false
                }
                'ReflectionClass::isUserDefined' {
                    $c = [string]$self.TargetClass
                    if ($c -ieq 'stdClass') { return $false }
                    if ($state.Classes.ContainsKey($c) -and $state.Classes[$c].PSObject.Properties['IsInternalPrelude'] -and [bool]$state.Classes[$c].IsInternalPrelude) { return $false }
                    if ($state.Interfaces.ContainsKey($c) -and $state.Interfaces[$c].PSObject.Properties['IsInternalPrelude'] -and [bool]$state.Interfaces[$c].IsInternalPrelude) { return $false }
                    return $true
                }
                'ReflectionClass::getShortName' {
                    $c = [string]$self.TargetClass
                    $idx = $c.LastIndexOf('\')
                    if ($idx -ge 0) { return (To-PhpBytes $c.Substring($idx + 1)) }
                    return (To-PhpBytes $c)
                }
                'ReflectionClass::getNamespaceName' {
                    $c = [string]$self.TargetClass
                    $idx = $c.LastIndexOf('\')
                    if ($idx -ge 0) { return (To-PhpBytes $c.Substring(0, $idx)) }
                    return [AllPhp.ByteValues.PhpBytes]::Empty
                }
                'ReflectionClass::isInterface' {
                    return [bool]$state.Interfaces.ContainsKey([string]$self.TargetClass)
                }
                'ReflectionClass::isTrait' {
                    return [bool]$state.Traits.ContainsKey([string]$self.TargetClass)
                }
                'ReflectionClass::isEnum' {
                    $c = [string]$self.TargetClass
                    return [bool]($state.Classes.ContainsKey($c) -and $state.Classes[$c].PSObject.Properties['Enum'] -and $state.Classes[$c].Enum)
                }
                'ReflectionClass::isAbstract' {
                    $c = [string]$self.TargetClass
                    if ($state.Interfaces.ContainsKey($c) -or $state.Traits.ContainsKey($c)) { return $true }
                    if ($state.Classes.ContainsKey($c)) { return [bool]$state.Classes[$c].Abstract }
                    return $false
                }
                'ReflectionClass::isFinal' {
                    $c = [string]$self.TargetClass
                    if ($state.Classes.ContainsKey($c)) { return [bool]$state.Classes[$c].Final }
                    return $false
                }
                'ReflectionClass::isReadOnly' {
                    $c = [string]$self.TargetClass
                    if ($state.Classes.ContainsKey($c) -and $state.Classes[$c].PSObject.Properties['Readonly']) { return [bool]$state.Classes[$c].Readonly }
                    return $false
                }
                'ReflectionClass::isInstantiable' {
                    $c = [string]$self.TargetClass
                    if ($c -ieq 'stdClass') { return $true }
                    if (-not $state.Classes.ContainsKey($c)) { return $false }
                    $def = $state.Classes[$c]
                    if ($def.Abstract -or ($def.PSObject.Properties['Enum'] -and $def.Enum)) { return $false }
                    $ctor = Find-OptionalPhpMethod $c '__construct'
                    if ($null -ne $ctor -and $ctor.Visibility -ne 'public') { return $false }
                    return $true
                }
                'ReflectionClass::getParentClass' {
                    $c = [string]$self.TargetClass
                    if ($state.Classes.ContainsKey($c) -and $null -ne $state.Classes[$c].Parent) {
                        return (Invoke-PhpExpr ([pscustomobject]@{
                            Kind='new'; Name='ReflectionClass'
                            Args=@([pscustomobject]@{Kind='literal'; Value=(To-PhpBytes ([string]$state.Classes[$c].Parent))})
                        }))
                    }
                    return $false
                }
                'ReflectionClass::getInterfaceNames' {
                    $c = [string]$self.TargetClass
                    $out = New-PhpArray
                    $seen = [System.Collections.Generic.HashSet[string]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
                    if ($state.Classes.ContainsKey($c)) {
                        foreach ($cls in (Get-PhpClassChain $c)) {
                            foreach ($ifName in @($cls.Interfaces)) {
                                foreach ($iface in (Get-PhpInterfaceChain $ifName)) {
                                    if ($seen.Add([string]$iface.Name)) {
                                        Set-PhpArrayItem $out $null (To-PhpBytes ([string]$iface.Name)) $true
                                    }
                                }
                            }
                        }
                        if ($null -ne (Find-OptionalPhpMethod $c '__toString') -and $seen.Add('Stringable')) {
                            Set-PhpArrayItem $out $null (To-PhpBytes 'Stringable') $true
                        }
                    } elseif ($state.Interfaces.ContainsKey($c)) {
                        $hasToStr = $false
                        foreach ($iface in (Get-PhpInterfaceChain $c)) {
                            if (-not (Test-PhpNameEqual ([string]$iface.Name) $c)) {
                                if ($seen.Add([string]$iface.Name)) {
                                    Set-PhpArrayItem $out $null (To-PhpBytes ([string]$iface.Name)) $true
                                }
                            }
                            if ($null -ne $iface.Methods -and $iface.Methods.ContainsKey('__toString')) {
                                $hasToStr = $true
                            }
                        }
                        if ($hasToStr -and $seen.Add('Stringable')) {
                            Set-PhpArrayItem $out $null (To-PhpBytes 'Stringable') $true
                        }
                    }
                    return $out
                }
                'ReflectionClass::implementsInterface' {
                    $c = [string]$self.TargetClass
                    $ifArg = $evalArgs[2]
                    $iface = if (Is-PhpObject $ifArg -and $ifArg.PSObject.Properties['TargetClass']) { [string]$ifArg.TargetClass } else { (Get-PhpHostText $ifArg).TrimStart('\') }
                    if ($phpPreludeTriggers.Contains($iface)) { Ensure-PhpPrelude }
                    if (-not $state.Interfaces.ContainsKey($iface) -and -not $state.Classes.ContainsKey($iface) -and -not $state.Traits.ContainsKey($iface)) {
                        [void](Invoke-PhpAutoload $iface)
                    }
                    if ($state.Classes.ContainsKey($iface)) {
                        Throw-PhpError 'ReflectionException' ($iface + ' is not an interface')
                    }
                    if ($state.Traits.ContainsKey($iface)) {
                        Throw-PhpError 'ReflectionException' ($iface + ' is not an interface')
                    }
                    if (-not $state.Interfaces.ContainsKey($iface)) {
                        Throw-PhpError 'ReflectionException' ('Interface "' + $iface + '" does not exist')
                    }
                    return (Test-PhpInstanceOf $c $iface)
                }
                'ReflectionClass::hasMethod' {
                    $c = [string]$self.TargetClass
                    $mName = Get-PhpHostText $evalArgs[2]
                    if ($state.Interfaces.ContainsKey($c)) { return $state.Interfaces[$c].Methods.ContainsKey($mName) }
                    if ($state.Traits.ContainsKey($c)) {
                        foreach ($m in $state.Traits[$c].Methods) { if (Test-PhpNameEqual $m.Name $mName) { return $true } }
                        return $false
                    }
                    return ($null -ne (Find-OptionalPhpMethod $c $mName))
                }
                'ReflectionClass::getMethod' {
                    $c = [string]$self.TargetClass
                    $mName = Get-PhpHostText $evalArgs[2]
                    return (Invoke-PhpExpr ([pscustomobject]@{
                        Kind='new'; Name='ReflectionMethod'
                        Args=@(
                            [pscustomobject]@{Kind='literal'; Value=(To-PhpBytes $c)},
                            [pscustomobject]@{Kind='literal'; Value=(To-PhpBytes $mName)}
                        )
                    }))
                }
                'ReflectionClass::getMethods' {
                    $c = [string]$self.TargetClass
                    $out = New-PhpArray
                    $seen = [System.Collections.Generic.HashSet[string]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
                    if ($state.Classes.ContainsKey($c)) {
                        foreach ($cls in (Get-PhpClassChain $c)) {
                            foreach ($m in $cls.Methods.Values) {
                                if ($seen.Add([string]$m.Name)) {
                                    $rm = Invoke-PhpExpr ([pscustomobject]@{
                                        Kind='new'; Name='ReflectionMethod'
                                        Args=@(
                                            [pscustomobject]@{Kind='literal'; Value=(To-PhpBytes $c)},
                                            [pscustomobject]@{Kind='literal'; Value=(To-PhpBytes ([string]$m.Name))}
                                        )
                                    })
                                    Set-PhpArrayItem $out $null $rm $true
                                }
                            }
                        }
                    } elseif ($state.Interfaces.ContainsKey($c)) {
                        foreach ($m in $state.Interfaces[$c].Methods.Values) {
                            $rm = Invoke-PhpExpr ([pscustomobject]@{
                                Kind='new'; Name='ReflectionMethod'
                                Args=@(
                                    [pscustomobject]@{Kind='literal'; Value=(To-PhpBytes $c)},
                                    [pscustomobject]@{Kind='literal'; Value=(To-PhpBytes ([string]$m.Name))}
                                )
                            })
                            Set-PhpArrayItem $out $null $rm $true
                        }
                    } elseif ($state.Traits.ContainsKey($c)) {
                        foreach ($m in $state.Traits[$c].Methods) {
                            $rm = Invoke-PhpExpr ([pscustomobject]@{
                                Kind='new'; Name='ReflectionMethod'
                                Args=@(
                                    [pscustomobject]@{Kind='literal'; Value=(To-PhpBytes $c)},
                                    [pscustomobject]@{Kind='literal'; Value=(To-PhpBytes ([string]$m.Name))}
                                )
                            })
                            Set-PhpArrayItem $out $null $rm $true
                        }
                    }
                    return $out
                }
                'ReflectionClass::hasProperty' {
                    $c = [string]$self.TargetClass
                    $pName = Get-PhpHostText $evalArgs[2]
                    if ($c -ieq 'stdClass') { return $false }
                    foreach ($cls in (Get-PhpClassChain $c)) {
                        foreach ($p in $cls.Properties) {
                            if ((Test-PhpRawNameEqual $p.Name $pName) -and ($cls.Name -ieq $c -or $p.Visibility -cne 'private')) {
                                return $true
                            }
                        }
                    }
                    return $false
                }
                'ReflectionClass::getProperty' {
                    $c = [string]$self.TargetClass
                    $pName = Get-PhpHostText $evalArgs[2]
                    $colonIdx = $pName.IndexOf('::')
                    if ($colonIdx -gt 0) {
                        $subCls = $pName.Substring(0, $colonIdx).TrimStart('\')
                        $subProp = $pName.Substring($colonIdx + 2)
                        return (Invoke-PhpExpr ([pscustomobject]@{
                            Kind='new'; Name='ReflectionProperty'
                            Args=@(
                                [pscustomobject]@{Kind='literal'; Value=(To-PhpBytes $subCls)},
                                [pscustomobject]@{Kind='literal'; Value=(To-PhpBytes $subProp)}
                            )
                        }))
                    }
                    return (Invoke-PhpExpr ([pscustomobject]@{
                        Kind='new'; Name='ReflectionProperty'
                        Args=@(
                            [pscustomobject]@{Kind='literal'; Value=(To-PhpBytes $c)},
                            [pscustomobject]@{Kind='literal'; Value=(To-PhpBytes $pName)}
                        )
                    }))
                }
                'ReflectionClass::getProperties' {
                    $c = [string]$self.TargetClass
                    $out = New-PhpArray
                    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                    if ($state.Classes.ContainsKey($c)) {
                        Ensure-PhpPrelude
                        foreach ($cls in (Get-PhpClassChain $c)) {
                            $isOwnCls = ($cls.Name -ieq $c)
                            foreach ($p in $cls.Properties) {
                                if (-not $isOwnCls -and $p.Visibility -ceq 'private') { continue }
                                if ($seen.Add([string]$p.Name)) {
                                    $rp = [pscustomobject]@{
                                        PhpType = 'object'; Id = (New-PhpObjectId); Class = 'ReflectionProperty'
                                        Props = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                                        PrivateProps = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                                        UnsetProps = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                                        TargetProp = $p
                                    }
                                    $rp.Props['name'] = To-PhpBytes ([string]$p.Name)
                                    $rp.Props['class'] = To-PhpBytes ([string]$p.Owner)
                                    if (-not $state.ParsingInternalPrelude) { [void]$state.TrackedObjects.Add($rp) }
                                    Set-PhpArrayItem $out $null $rp $true
                                }
                            }
                        }
                    }
                    return $out
                }
                'ReflectionClass::getDefaultProperties' {
                    $c = [string]$self.TargetClass
                    $out = New-PhpArray
                    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                    if ($state.Classes.ContainsKey($c)) {
                        foreach ($cls in (Get-PhpClassChain $c)) {
                            $isOwnCls = ($cls.Name -ieq $c)
                            foreach ($p in $cls.Properties) {
                                if (-not $isOwnCls -and $p.Visibility -ceq 'private') { continue }
                                if (-not $seen.Add([string]$p.Name)) { continue }
                                $hasType = (-not [string]::IsNullOrEmpty([string]$p.TypeName))
                                if ($null -ne $p.Default) {
                                    $prevDefCtx = $state.ClassContext
                                    $state.ClassContext = [string]$p.Owner
                                    $prevDefInConst = ($state.ContainsKey('InConstExpr') -and [bool]$state['InConstExpr'])
                                    $state['InConstExpr'] = $true
                                    try {
                                        $defVal = Invoke-PhpExpr $p.Default
                                    } finally {
                                        $state.ClassContext = $prevDefCtx
                                        $state['InConstExpr'] = $prevDefInConst
                                    }
                                    Set-PhpArrayItem $out ([string]$p.Name) (Copy-PhpValue $defVal) $false
                                } elseif (-not $hasType) {
                                    Set-PhpArrayItem $out ([string]$p.Name) $null $false
                                }
                            }
                        }
                    }
                    return $out
                }
                'ReflectionClass::hasConstant' {
                    $c = [string]$self.TargetClass
                    $kName = Get-PhpHostText $evalArgs[2]
                    if ($state.Classes.ContainsKey($c)) {
                        foreach ($cls in (Get-PhpClassChain $c)) {
                            if ($cls.Constants.ContainsKey($kName)) { return $true }
                        }
                    } elseif ($state.Interfaces.ContainsKey($c)) {
                        foreach ($iface in (Get-PhpInterfaceChain $c)) {
                            if ($iface.Constants.ContainsKey($kName)) { return $true }
                        }
                    }
                    return $false
                }
                'ReflectionClass::getConstant' {
                    $c = [string]$self.TargetClass
                    $kName = Get-PhpHostText $evalArgs[2]
                    if ($state.Classes.ContainsKey($c)) {
                        foreach ($cls in (Get-PhpClassChain $c)) {
                            if ($cls.Constants.ContainsKey($kName)) {
                                $ce = $cls.Constants[$kName]
                                if ($ce.Visibility -ceq 'private' -and -not (Test-PhpNameEqual $cls.Name $c)) { continue }
                                return (Evaluate-PhpLazyConstantEntry $ce $kName)
                            }
                        }
                        foreach ($cls in (Get-PhpClassChain $c)) {
                            foreach ($ifaceName in $cls.Interfaces) {
                                foreach ($iface in (Get-PhpInterfaceChain $ifaceName)) {
                                    if ($iface.Constants.ContainsKey($kName)) {
                                        return (Evaluate-PhpLazyConstantEntry $iface.Constants[$kName] $kName)
                                    }
                                }
                            }
                        }
                    } elseif ($state.Interfaces.ContainsKey($c)) {
                        foreach ($iface in (Get-PhpInterfaceChain $c)) {
                            if ($iface.Constants.ContainsKey($kName)) { return (Evaluate-PhpLazyConstantEntry $iface.Constants[$kName] $kName) }
                        }
                    } elseif ($state.Traits.ContainsKey($c)) {
                        $trDefC = $state.Traits[$c]
                        if ($trDefC.PSObject.Properties['ConstantEntries'] -and $trDefC.ConstantEntries.ContainsKey($kName)) {
                            return (Evaluate-PhpLazyConstantEntry $trDefC.ConstantEntries[$kName] $kName)
                        }
                    }
                    return $false
                }
                'ReflectionClass::getTraitNames' {
                    $c = [string]$self.TargetClass
                    $out = New-PhpArray
                    if ($state.Classes.ContainsKey($c) -and $state.Classes[$c].PSObject.Properties['Traits'] -and $null -ne $state.Classes[$c].Traits) {
                        foreach ($tn in @($state.Classes[$c].Traits)) {
                            $tDisp = if ($state.Traits.ContainsKey($tn)) { [string]$state.Traits[$tn].Name } else { [string]$tn }
                            Set-PhpArrayItem $out $null (To-PhpBytes $tDisp) $true
                        }
                    } elseif ($state.Traits.ContainsKey($c) -and $state.Traits[$c].PSObject.Properties['Traits'] -and $null -ne $state.Traits[$c].Traits) {
                        foreach ($tn in @($state.Traits[$c].Traits)) {
                            $tDisp = if ($state.Traits.ContainsKey($tn)) { [string]$state.Traits[$tn].Name } else { [string]$tn }
                            Set-PhpArrayItem $out $null (To-PhpBytes $tDisp) $true
                        }
                    }
                    return $out
                }
                'ReflectionClass::getTraitAliases' {
                    $c = [string]$self.TargetClass
                    $out = New-PhpArray
                    if ($state.Classes.ContainsKey($c) -and $state.Classes[$c].PSObject.Properties['TraitAliases'] -and $null -ne $state.Classes[$c].TraitAliases) {
                        $taMap = $state.Classes[$c].TraitAliases
                        foreach ($ak in @($taMap.Keys)) {
                            Set-PhpArrayItem $out ([string]$ak) (To-PhpBytes ([string]$taMap[$ak])) $false
                        }
                    }
                    return $out
                }
                'ReflectionClass::getConstants' {
                    $c = [string]$self.TargetClass
                    $out = New-PhpArray
                    if ($state.Classes.ContainsKey($c)) {
                        $chain = Get-PhpClassChain $c
                        for ($i = $chain.Count - 1; $i -ge 0; $i--) {
                            foreach ($ifaceName in $chain[$i].Interfaces) {
                                foreach ($iface in (Get-PhpInterfaceChain $ifaceName)) {
                                    foreach ($k in $iface.Constants.Keys) {
                                        Set-PhpArrayItem $out $k (Evaluate-PhpLazyConstantEntry $iface.Constants[$k] $k) $false
                                    }
                                }
                            }
                            foreach ($k in $chain[$i].Constants.Keys) {
                                $ce = $chain[$i].Constants[$k]
                                if ($i -gt 0 -and $ce.Visibility -ceq 'private') { continue }
                                Set-PhpArrayItem $out $k (Evaluate-PhpLazyConstantEntry $ce $k) $false
                            }
                        }
                    } elseif ($state.Interfaces.ContainsKey($c)) {
                        foreach ($iface in (Get-PhpInterfaceChain $c)) {
                            foreach ($k in $iface.Constants.Keys) {
                                Set-PhpArrayItem $out $k (Evaluate-PhpLazyConstantEntry $iface.Constants[$k] $k) $false
                            }
                        }
                    } elseif ($state.Traits.ContainsKey($c)) {
                        $trDefC = $state.Traits[$c]
                        if ($trDefC.PSObject.Properties['ConstantEntries']) {
                            foreach ($k in $trDefC.ConstantEntries.Keys) {
                                Set-PhpArrayItem $out $k (Evaluate-PhpLazyConstantEntry $trDefC.ConstantEntries[$k] $k) $false
                            }
                        }
                    }
                    return $out
                }
                'ReflectionClass::getReflectionConstant' {
                    $c = [string]$self.TargetClass
                    $kName = Get-PhpHostText $evalArgs[2]
                    $found = $false
                    if ($state.Classes.ContainsKey($c)) {
                        foreach ($cls in (Get-PhpClassChain $c)) {
                            if ($cls.Constants.ContainsKey($kName)) {
                                $ce = $cls.Constants[$kName]
                                if ($ce.Visibility -ceq 'private' -and -not (Test-PhpNameEqual $cls.Name $c)) { continue }
                                $found = $true; break
                            }
                        }
                        if (-not $found) {
                            foreach ($cls in (Get-PhpClassChain $c)) {
                                foreach ($ifaceName in $cls.Interfaces) {
                                    foreach ($iface in (Get-PhpInterfaceChain $ifaceName)) {
                                        if ($iface.Constants.ContainsKey($kName)) { $found = $true; break }
                                    }
                                    if ($found) { break }
                                }
                                if ($found) { break }
                            }
                        }
                    } elseif ($state.Interfaces.ContainsKey($c)) {
                        foreach ($iface in (Get-PhpInterfaceChain $c)) {
                            if ($iface.Constants.ContainsKey($kName)) { $found = $true; break }
                        }
                    } elseif ($state.Traits.ContainsKey($c)) {
                        $trDefC = $state.Traits[$c]
                        if ($trDefC.PSObject.Properties['ConstantEntries'] -and $trDefC.ConstantEntries.ContainsKey($kName)) {
                            $found = $true
                        }
                    }
                    if (-not $found) { return $false }
                    return (Invoke-PhpExpr ([pscustomobject]@{
                        Kind='new'; Name='ReflectionClassConstant'
                        Args=@(
                            [pscustomobject]@{Kind='literal'; Value=(To-PhpBytes $c)},
                            [pscustomobject]@{Kind='literal'; Value=(To-PhpBytes $kName)}
                        )
                    }))
                }
                'ReflectionClass::getReflectionConstants' {
                    $c = [string]$self.TargetClass
                    $filter = if ($evalArgs.Count -ge 3 -and $null -ne $evalArgs[2]) { [long]$evalArgs[2] } else { $null }
                    $out = New-PhpArray
                    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                    $matchFilter = {
                        param($ce)
                        if ($null -eq $filter) { return $true }
                        $bit = if ($ce.Visibility -ceq 'public') { [long]1 } elseif ($ce.Visibility -ceq 'protected') { [long]2 } else { [long]4 }
                        return (($filter -band $bit) -ne 0)
                    }
                    if ($state.Classes.ContainsKey($c)) {
                        $chain = Get-PhpClassChain $c
                        for ($ci = 0; $ci -lt $chain.Count; $ci++) {
                            $cls = $chain[$ci]
                            foreach ($k in $cls.Constants.Keys) {
                                $ce = $cls.Constants[$k]
                                if ($ci -gt 0 -and $ce.Visibility -ceq 'private') { continue }
                                if ($seen.Add([string]$k) -and (& $matchFilter $ce)) {
                                    $rcc = Invoke-PhpExpr ([pscustomobject]@{
                                        Kind='new'; Name='ReflectionClassConstant'
                                        Args=@(
                                            [pscustomobject]@{Kind='literal'; Value=(To-PhpBytes ([string]$cls.Name))},
                                            [pscustomobject]@{Kind='literal'; Value=(To-PhpBytes ([string]$k))}
                                        )
                                    })
                                    Set-PhpArrayItem $out $null $rcc $true
                                }
                            }
                            foreach ($ifaceName in $cls.Interfaces) {
                                foreach ($iface in (Get-PhpInterfaceChain $ifaceName)) {
                                    foreach ($k in $iface.Constants.Keys) {
                                        $ce = $iface.Constants[$k]
                                        if ($seen.Add([string]$k) -and (& $matchFilter $ce)) {
                                            $rcc = Invoke-PhpExpr ([pscustomobject]@{
                                                Kind='new'; Name='ReflectionClassConstant'
                                                Args=@(
                                                    [pscustomobject]@{Kind='literal'; Value=(To-PhpBytes ([string]$iface.Name))},
                                                    [pscustomobject]@{Kind='literal'; Value=(To-PhpBytes ([string]$k))}
                                                )
                                            })
                                            Set-PhpArrayItem $out $null $rcc $true
                                        }
                                    }
                                }
                            }
                        }
                    } elseif ($state.Interfaces.ContainsKey($c)) {
                        foreach ($iface in (Get-PhpInterfaceChain $c)) {
                            foreach ($k in $iface.Constants.Keys) {
                                $ce = $iface.Constants[$k]
                                if ($seen.Add([string]$k) -and (& $matchFilter $ce)) {
                                    $rcc = Invoke-PhpExpr ([pscustomobject]@{
                                        Kind='new'; Name='ReflectionClassConstant'
                                        Args=@(
                                            [pscustomobject]@{Kind='literal'; Value=(To-PhpBytes ([string]$iface.Name))},
                                            [pscustomobject]@{Kind='literal'; Value=(To-PhpBytes ([string]$k))}
                                        )
                                    })
                                    Set-PhpArrayItem $out $null $rcc $true
                                }
                            }
                        }
                    } elseif ($state.Traits.ContainsKey($c)) {
                        $trDefC = $state.Traits[$c]
                        if ($trDefC.PSObject.Properties['ConstantEntries']) {
                            foreach ($k in $trDefC.ConstantEntries.Keys) {
                                $ce = $trDefC.ConstantEntries[$k]
                                if ($seen.Add([string]$k) -and (& $matchFilter $ce)) {
                                    $rcc = Invoke-PhpExpr ([pscustomobject]@{
                                        Kind='new'; Name='ReflectionClassConstant'
                                        Args=@(
                                            [pscustomobject]@{Kind='literal'; Value=(To-PhpBytes ([string]$trDefC.Name))},
                                            [pscustomobject]@{Kind='literal'; Value=(To-PhpBytes ([string]$k))}
                                        )
                                    })
                                    Set-PhpArrayItem $out $null $rcc $true
                                }
                            }
                        }
                    }
                    return $out
                }
                'ReflectionClass::getDocComment' {
                    $saveComments = if ($state.Ini.ContainsKey('opcache.save_comments')) { [string]$state.Ini['opcache.save_comments'] } else { '1' }
                    if ($saveComments -in @('0','false','off','no','')) { return $false }
                    $c = [string]$self.TargetClass
                    $doc = ''
                    if ($state.Classes.ContainsKey($c) -and $state.Classes[$c].PSObject.Properties['DocComment']) { $doc = [string]$state.Classes[$c].DocComment }
                    elseif ($state.Interfaces.ContainsKey($c) -and $state.Interfaces[$c].PSObject.Properties['DocComment']) { $doc = [string]$state.Interfaces[$c].DocComment }
                    elseif ($state.Traits.ContainsKey($c) -and $state.Traits[$c].PSObject.Properties['DocComment']) { $doc = [string]$state.Traits[$c].DocComment }
                    if ([string]::IsNullOrEmpty($doc)) { return $false }
                    return (To-PhpBytes $doc)
                }
                'ReflectionClass::getAttributes' {
                    $c = [string]$self.TargetClass
                    $attrs = @()
                    $clsSub = 'class'
                    if ($state.Classes.ContainsKey($c)) {
                        $cDef = $state.Classes[$c]
                        if ($cDef.PSObject.Properties['Attributes']) { $attrs = $cDef.Attributes }
                        if ($cDef.PSObject.Properties['Enum'] -and [bool]$cDef.Enum) { $clsSub = 'enum' }
                        elseif ($cDef.PSObject.Properties['Abstract'] -and [bool]$cDef.Abstract) { $clsSub = 'abstract class' }
                        elseif ($cDef.PSObject.Properties['Readonly'] -and [bool]$cDef.Readonly) { $clsSub = 'readonly class' }
                    } elseif ($state.Interfaces.ContainsKey($c)) {
                        $clsSub = 'interface'
                        if ($state.Interfaces[$c].PSObject.Properties['Attributes']) { $attrs = $state.Interfaces[$c].Attributes }
                    } elseif ($state.Traits.ContainsKey($c)) {
                        $clsSub = 'trait'
                        if ($state.Traits[$c].PSObject.Properties['Attributes']) { $attrs = $state.Traits[$c].Attributes }
                    }
                    $filter = if ($evalArgs.Count -ge 3) { $evalArgs[2] } else { $null }
                    $flags = if ($evalArgs.Count -ge 4) { [long]$evalArgs[3] } else { [long]0 }
                    return (Build-PhpReflectionAttributes $attrs $filter $flags $c 'class' '' '' 'ReflectionClass' $clsSub $c)
                }
                'ReflectionClass::newInstance' {
                    $c = [string]$self.TargetClass
                    if ($state.Classes.ContainsKey($c) -and $state.Classes[$c].PSObject.Properties['Enum'] -and [bool]$state.Classes[$c].Enum) {
                        Throw-PhpError 'Error' ('Cannot instantiate enum ' + (Format-PhpClassDisplayName $c))
                    }
                    $passedArr = $evalArgs[2]
                    $argNodes = [System.Collections.Generic.List[object]]::new()
                    if (Is-PhpArray $passedArr) {
                        foreach ($k in $passedArr.Items.Keys) {
                            $v = $passedArr.Items[$k]
                            if (-not $k.IsInteger) {
                                [void]$argNodes.Add([pscustomobject]@{
                                    Kind='named_argument'; Name=(Get-PhpHostText $k.BytesValue)
                                    Expr=[pscustomobject]@{Kind='literal'; Value=$v}
                                })
                            } else {
                                [void]$argNodes.Add([pscustomobject]@{Kind='literal'; Value=$v})
                            }
                        }
                    }
                    return (Invoke-PhpExpr ([pscustomobject]@{
                        Kind='new'; Name=$c; Args=$argNodes.ToArray()
                    }))
                }
                'ReflectionClass::newInstanceWithoutConstructor' {
                    $c = [string]$self.TargetClass
                    if ($c -ieq 'stdClass') { return (New-PhpStdObject) }
                    if ($state.Classes.ContainsKey($c) -and $state.Classes[$c].PSObject.Properties['Enum'] -and [bool]$state.Classes[$c].Enum) {
                        Throw-PhpError 'Error' ('Cannot instantiate enum ' + (Format-PhpClassDisplayName $c))
                    }
                    $chain = Get-PhpClassChain $c
                    if ($state.Classes[$c].Abstract) { Throw-PhpError 'ReflectionException' "Class $c is an abstract class" }
                    if ([bool]$state.Classes[$c].Final -and $state.Classes[$c].PSObject.Properties['IsInternalPrelude'] -and [bool]$state.Classes[$c].IsInternalPrelude) {
                        Throw-PhpError 'ReflectionException' ("Class $c is an internal class marked as final that cannot be instantiated without invoking its constructor")
                    }
                    $object = [pscustomobject]@{
                        PhpType='object'; Id=(New-PhpObjectId); Class=$c
                        Props=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                        PrivateProps=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                    }
                    if (-not $state.ParsingInternalPrelude) { [void]$state.TrackedObjects.Add($object) }
                    Initialize-PhpObjectProperties $object $chain $false
                    return $object
                }
                'ReflectionClass::newLazyGhost' {
                    $c = [string]$self.TargetClass
                    $opts = if ($evalArgs.Count -ge 4 -and $null -ne $evalArgs[3]) { [long]$evalArgs[3] } else { [long]0 }
                    return (Create-Or-Reset-PhpLazyObject $c $null 'ghost' $evalArgs[2] $opts 'newLazyGhost' 2)
                }
                'ReflectionClass::newLazyProxy' {
                    $c = [string]$self.TargetClass
                    $opts = if ($evalArgs.Count -ge 4 -and $null -ne $evalArgs[3]) { [long]$evalArgs[3] } else { [long]0 }
                    return (Create-Or-Reset-PhpLazyObject $c $null 'proxy' $evalArgs[2] $opts 'newLazyProxy' 2)
                }
                'ReflectionClass::resetAsLazyGhost' {
                    $c = [string]$self.TargetClass
                    $opts = if ($evalArgs.Count -ge 5 -and $null -ne $evalArgs[4]) { [long]$evalArgs[4] } else { [long]0 }
                    [void](Create-Or-Reset-PhpLazyObject $c $evalArgs[2] 'ghost' $evalArgs[3] $opts 'resetAsLazyGhost' 3)
                    return $null
                }
                'ReflectionClass::resetAsLazyProxy' {
                    $c = [string]$self.TargetClass
                    $opts = if ($evalArgs.Count -ge 5 -and $null -ne $evalArgs[4]) { [long]$evalArgs[4] } else { [long]0 }
                    [void](Create-Or-Reset-PhpLazyObject $c $evalArgs[2] 'proxy' $evalArgs[3] $opts 'resetAsLazyProxy' 3)
                    return $null
                }
                'ReflectionClass::initializeLazyObject' {
                    $c = [string]$self.TargetClass
                    $obj = $evalArgs[2]
                    Assert-PhpReflectorMatchesObject $c $obj 'initializeLazyObject'
                    return (Initialize-PhpLazyObject $obj)
                }
                'ReflectionClass::isUninitializedLazyObject' {
                    $c = [string]$self.TargetClass
                    $obj = $evalArgs[2]
                    Assert-PhpReflectorMatchesObject $c $obj 'isUninitializedLazyObject'
                    $leaf = Resolve-PhpRealObject $obj
                    return (Test-PhpIsUninitializedLazy $leaf)
                }
                'ReflectionClass::markLazyObjectAsInitialized' {
                    $c = [string]$self.TargetClass
                    $obj = $evalArgs[2]
                    Assert-PhpReflectorMatchesObject $c $obj 'markLazyObjectAsInitialized'
                    $leaf = Resolve-PhpRealObject $obj
                    if ($leaf.PSObject.Properties['LazyState'] -and $null -ne $leaf.LazyState) {
                        if ([bool]$leaf.LazyState.Initializing) {
                            Throw-PhpError 'Error' 'Can not mark an object as initialized while it is being initialized'
                        }
                        if (-not [bool]$leaf.LazyState.Initialized) {
                            $eligibleSlots = Get-PhpLazyEligibleSlots $leaf.Class
                            foreach ($sl in $eligibleSlots) {
                                if ($null -ne $leaf.LazyState.LazyProps -and $leaf.LazyState.LazyProps.Contains([string]$sl.SlotKey)) {
                                    Apply-PhpLazyDefaultToSlot $leaf $sl
                                }
                            }
                            $leaf.LazyState = $null
                        }
                    }
                    return $obj
                }
                'ReflectionClass::getLazyInitializer' {
                    $c = [string]$self.TargetClass
                    $obj = $evalArgs[2]
                    Assert-PhpReflectorMatchesObject $c $obj 'getLazyInitializer'
                    $leaf = Resolve-PhpRealObject $obj
                    if (Test-PhpIsUninitializedLazy $leaf) {
                        return $leaf.LazyState.Initializer
                    }
                    return $null
                }
                'ReflectionClass::__toString' {
                    $c = [string]$self.TargetClass
                    $isObjRef = ($self.Class -ieq 'ReflectionObject' -or (Test-PhpInstanceOf $self.Class 'ReflectionObject'))
                    $clsMeta = if ($state.Classes.ContainsKey($c)) { $state.Classes[$c] } elseif ($state.Interfaces.ContainsKey($c)) { $state.Interfaces[$c] } elseif ($state.Traits.ContainsKey($c)) { $state.Traits[$c] } else { $null }
                    $isEnumCls = ($null -ne $clsMeta -and $clsMeta.PSObject.Properties['Enum'] -and [bool]$clsMeta.Enum)
                    $hdrKind = if ($isObjRef) { 'Object of class' } elseif ($isEnumCls) { 'Enum' } elseif ($state.Interfaces.ContainsKey($c)) { 'Interface' } elseif ($state.Traits.ContainsKey($c)) { 'Trait' } else { 'Class' }
                    $instProps = [System.Collections.Generic.List[object]]::new()
                    $statProps = [System.Collections.Generic.List[object]]::new()
                    $instMethods = [System.Collections.Generic.List[object]]::new()
                    $statMethods = [System.Collections.Generic.List[object]]::new()
                    $constList = [System.Collections.Generic.List[object]]::new()
                    if ($null -ne $clsMeta -and $state.Classes.ContainsKey($c)) {
                        $seenP = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                        foreach ($chainC in (Get-PhpClassChain $c)) {
                            $isOwn = ($chainC.Name -ieq $c)
                            foreach ($p in $chainC.Properties) {
                                if (-not $isOwn -and $p.Visibility -ceq 'private') { continue }
                                if ($seenP.Add([string]$p.Name)) {
                                    if ([bool]$p.Static) { [void]$statProps.Add($p) } else { [void]$instProps.Add($p) }
                                }
                            }
                        }
                        $seenM = [System.Collections.Generic.HashSet[string]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
                        foreach ($chainC in (Get-PhpClassChain $c)) {
                            foreach ($m in $chainC.Methods.Values) {
                                if ($seenM.Add([string]$m.Name)) {
                                    if ([bool]$m.Static) { [void]$statMethods.Add($m) } else { [void]$instMethods.Add($m) }
                                }
                            }
                        }
                        $seenK = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                        foreach ($chainC in (Get-PhpClassChain $c)) {
                            $isOwn = ($chainC.Name -ieq $c)
                            foreach ($kName in $chainC.Constants.Keys) {
                                $kc = $chainC.Constants[$kName]
                                if (-not $isOwn -and $kc.Visibility -ceq 'private') { continue }
                                if ($seenK.Add([string]$kName)) { [void]$constList.Add([pscustomobject]@{ Name=$kName; Entry=$kc }) }
                            }
                        }
                    }
                    $sbRc = [System.Text.StringBuilder]::new()
                    $isInternalCls = ($null -ne $clsMeta -and $clsMeta.PSObject.Properties['IsInternalPrelude'] -and [bool]$clsMeta.IsInternalPrelude)
                    $flagsParts = [System.Collections.Generic.List[string]]::new()
                    [void]$flagsParts.Add($(if ($isInternalCls) { '<internal>' } else { '<user>' }))
                    if ($hdrKind -ceq 'Class' -and $state.Classes.ContainsKey($c)) {
                        $hasHookedProp = $false
                        foreach ($ipChk in $instProps) {
                            if (($ipChk.PSObject.Properties['GetHook'] -and $null -ne $ipChk.GetHook) -or ($ipChk.PSObject.Properties['SetHook'] -and $null -ne $ipChk.SetHook)) {
                                $hasHookedProp = $true; break
                            }
                        }
                        $isIterCls = $hasHookedProp -or ($state.Interfaces.ContainsKey('Traversable') -and (Test-PhpImplements $c 'Traversable'))
                        if ($isIterCls) { [void]$flagsParts.Add('<iterateable>') }
                    }
                    $hdrDesc = [System.Collections.Generic.List[string]]::new()
                    if ($hdrKind -ceq 'Enum') {
                        [void]$hdrDesc.Add('enum')
                    } elseif ($hdrKind -ceq 'Class' -and $null -ne $clsMeta) {
                        if ($clsMeta.PSObject.Properties['Final'] -and [bool]$clsMeta.Final) { [void]$hdrDesc.Add('final') }
                        if ($clsMeta.PSObject.Properties['Abstract'] -and [bool]$clsMeta.Abstract) { [void]$hdrDesc.Add('abstract') }
                        if ($clsMeta.PSObject.Properties['Readonly'] -and [bool]$clsMeta.Readonly) { [void]$hdrDesc.Add('readonly') }
                        [void]$hdrDesc.Add('class')
                    } elseif ($hdrKind -ceq 'Interface') {
                        [void]$hdrDesc.Add('interface')
                    } elseif ($hdrKind -ceq 'Trait') {
                        [void]$hdrDesc.Add('trait')
                    }
                    [void]$hdrDesc.Add((Format-PhpClassDisplayName $c))
                    if ($null -ne $clsMeta -and $clsMeta.PSObject.Properties['Parent'] -and -not [string]::IsNullOrEmpty([string]$clsMeta.Parent)) {
                        [void]$hdrDesc.Add('extends ' + (Format-PhpClassDisplayName ([string]$clsMeta.Parent)))
                    }
                    if ($null -ne $clsMeta -and $clsMeta.PSObject.Properties['Interfaces'] -and @($clsMeta.Interfaces).Count -gt 0) {
                        $ifDisp = @($clsMeta.Interfaces | ForEach-Object { Format-PhpClassDisplayName ([string]$_) })
                        [void]$hdrDesc.Add('implements ' + ($ifDisp -join ', '))
                    }
                    [void]$sbRc.Append($hdrKind + ' [ ' + ($flagsParts -join ' ') + ' ' + ($hdrDesc -join ' ') + " ] {`n")
                    $clsMetaLine = if ($null -ne $clsMeta -and $clsMeta.PSObject.Properties['DefinitionLine'] -and [long]$clsMeta.DefinitionLine -gt 0) {
                        [long]$clsMeta.DefinitionLine
                    } elseif ($null -ne $clsMeta -and $clsMeta.PSObject.Properties['Line'] -and [long]$clsMeta.Line -gt 0) {
                        [long]$clsMeta.Line
                    } else { [long]0 }
                    if (-not $isInternalCls -and $clsMetaLine -gt 0) {
                        $cSrc = if ($clsMeta.PSObject.Properties['SourcePath'] -and -not [string]::IsNullOrEmpty([string]$clsMeta.SourcePath)) { [string]$clsMeta.SourcePath } else { [string]$state.ScriptName }
                        $cEnd = if ($clsMeta.PSObject.Properties['EndLine'] -and [long]$clsMeta.EndLine -gt 0) { [long]$clsMeta.EndLine } else { $clsMetaLine }
                        [void]$sbRc.Append("  @@ " + $cSrc + " " + $clsMetaLine + "-" + $cEnd + "`n")
                    }
                    [void]$sbRc.Append("`n  - Constants [" + $constList.Count + "] {`n")
                    foreach ($ck in $constList) {
                        [void]$sbRc.Append("    " + (Format-PhpReflectionConstantLine $ck.Entry $ck.Name) + "`n")
                    }
                    [void]$sbRc.Append("  }`n")
                    [void]$sbRc.Append("`n  - Static properties [" + $statProps.Count + "] {`n")
                    foreach ($sp in $statProps) {
                        $spParts = [System.Collections.Generic.List[string]]::new()
                        [void]$spParts.Add([string]$sp.Visibility)
                        [void]$spParts.Add('static')
                        if (-not [string]::IsNullOrEmpty([string]$sp.TypeName)) { [void]$spParts.Add((Get-PhpDeclaredTypeDisplay ([string]$sp.TypeName))) }
                        [void]$sbRc.Append("    Property [ " + ($spParts -join ' ') + " `$" + [string]$sp.Name + " ]`n")
                    }
                    [void]$sbRc.Append("  }`n")
                    $appendRcMethods = {
                        param($mList, [bool]$isStaticSec)
                        for ($imi = 0; $imi -lt $mList.Count; $imi++) {
                            $im = $mList[$imi]
                            if ($imi -gt 0) { [void]$sbRc.Append("`n") }
                            $mInt = ($im.PSObject.Properties['IsInternal'] -and [bool]$im.IsInternal) -or $isInternalCls
                            $mTagParts = [System.Collections.Generic.List[string]]::new()
                            [void]$mTagParts.Add($(if ($mInt) { 'internal' } else { 'user' }))
                            $imOwner = if ($im.PSObject.Properties['Owner'] -and -not [string]::IsNullOrEmpty([string]$im.Owner)) { [string]$im.Owner } else { $c }
                            if (-not (Test-PhpNameEqual $imOwner $c)) {
                                [void]$mTagParts.Add('inherits ' + (Format-PhpClassDisplayName $imOwner))
                            }
                            $protoOwner = ''
                            if ($state.Classes.ContainsKey($c)) {
                                $cChainProto = Get-PhpClassChain $c
                                $ownerChainIdx = -1
                                for ($pci = 0; $pci -lt $cChainProto.Count; $pci++) {
                                    if (Test-PhpNameEqual ([string]$cChainProto[$pci].Name) $imOwner) { $ownerChainIdx = $pci; break }
                                }
                                if ($ownerChainIdx -ge 0) {
                                    for ($pci = $ownerChainIdx + 1; $pci -lt $cChainProto.Count; $pci++) {
                                        $ancCls = $cChainProto[$pci]
                                        if ($ancCls.Methods.ContainsKey($im.Name) -and $ancCls.Methods[$im.Name].Visibility -cne 'private') {
                                            $protoOwner = [string]$ancCls.Name
                                            break
                                        }
                                    }
                                    for ($pci = $cChainProto.Count - 1; $pci -ge 0; $pci--) {
                                        foreach ($ifcRootName in @($cChainProto[$pci].Interfaces)) {
                                            foreach ($ifcNode in (Get-PhpInterfaceChain ([string]$ifcRootName))) {
                                                if ($ifcNode.Methods.ContainsKey($im.Name)) {
                                                    $protoOwner = [string]$ifcNode.Name
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                            if ($protoOwner.Length -gt 0 -and -not (Test-PhpNameEqual $protoOwner $imOwner)) {
                                [void]$mTagParts.Add('prototype ' + (Format-PhpClassDisplayName $protoOwner))
                            }
                            if ([string]$im.Name -ieq '__construct') { [void]$mTagParts.Add('ctor') }
                            $mTag = '<' + ($mTagParts -join ', ') + '>'
                            $mModifiers = [System.Collections.Generic.List[string]]::new()
                            if ([bool]$im.Final) { [void]$mModifiers.Add('final') }
                            if ([bool]$im.Abstract) { [void]$mModifiers.Add('abstract') }
                            if ($isStaticSec) { [void]$mModifiers.Add('static') }
                            [void]$mModifiers.Add([string]$im.Visibility)
                            [void]$sbRc.Append("    Method [ " + $mTag + ' ' + ($mModifiers -join ' ') + " method " + [string]$im.Name + " ] {`n")
                            if (-not $mInt -and $im.PSObject.Properties['DefinitionLine'] -and [long]$im.DefinitionLine -gt 0) {
                                $mSrc = if ($null -ne $clsMeta -and $clsMeta.PSObject.Properties['SourcePath'] -and -not [string]::IsNullOrEmpty([string]$clsMeta.SourcePath)) { [string]$clsMeta.SourcePath } else { [string]$state.ScriptName }
                                $mLn = [long]$im.DefinitionLine
                                $mEndLn = if ($im.PSObject.Properties['EndLine'] -and [long]$im.EndLine -ge $mLn) { [long]$im.EndLine } else { $mLn }
                                [void]$sbRc.Append("      @@ " + $mSrc + " " + $mLn + " - " + $mEndLn + "`n")
                            }
                            [object[]]$mps = @(if ($null -ne $im.Params) { $im.Params })
                            $hasRcRet = ($im.PSObject.Properties['ReturnType'] -and -not [string]::IsNullOrEmpty([string]$im.ReturnType))
                            if ($mps.Count -gt 0 -or $hasRcRet) {
                                [void]$sbRc.Append("`n      - Parameters [" + $mps.Count + "] {`n")
                                for ($pi = 0; $pi -lt $mps.Count; $pi++) {
                                    [void]$sbRc.Append("        " + (Format-PhpReflectionParameterLine $mps[$pi] $pi) + "`n")
                                }
                                [void]$sbRc.Append("      }`n")
                            }
                            if ($hasRcRet) {
                                [void]$sbRc.Append("      - Return [ " + (Get-PhpDeclaredTypeDisplay ([string]$im.ReturnType)) + " ]`n")
                            }
                            [void]$sbRc.Append("    }`n")
                        }
                    }
                    [void]$sbRc.Append("`n  - Static methods [" + $statMethods.Count + "] {`n")
                    & $appendRcMethods $statMethods $true
                    [void]$sbRc.Append("  }`n")
                    [void]$sbRc.Append("`n  - Properties [" + $instProps.Count + "] {`n")
                    foreach ($ip in $instProps) {
                        [void]$sbRc.Append("    " + (Format-PhpReflectionPropertyLine $ip) + "`n")
                    }
                    [void]$sbRc.Append("  }`n")
                    [void]$sbRc.Append("`n  - Methods [" + $instMethods.Count + "] {`n")
                    & $appendRcMethods $instMethods $false
                    [void]$sbRc.Append("  }`n}`n")
                    return (To-PhpBytes $sbRc.ToString())
                }
                'ReflectionFunction::__construct' {
                    $target = $evalArgs[2]
                    $def = $null
                    $closureObj = $null
                    if ($null -ne $target -and $target.PSObject.Properties['PhpType'] -and $target.PhpType -ceq 'closure') {
                        $def = $target.Definition
                        $closureObj = $target
                        $self.Props['name'] = To-PhpBytes (Get-PhpClosureDisplayName $target $def)
                    } elseif ($null -ne $target -and $target.PSObject.Properties['PhpType'] -and $target.PhpType -ceq 'first_class_callable') {
                        $closureObj = $target
                        $def = Get-PhpFccSignatureDef $target
                        if ($null -eq $def) {
                            $def = [pscustomobject]@{ Kind='functiondef'; Name=[string]$target.Name; Params=@(); SourcePath=''; DefinitionLine=0; ReturnType=''; ReturnByRef=$false; Attributes=@(); IsInternal=$true }
                        }
                        if ($target.Mode -ceq 'function') {
                            $self.Props['name'] = To-PhpBytes ([string]$target.Name)
                        } else {
                            $fnClsOwn = if ($null -ne $def -and $def.PSObject.Properties['Owner'] -and -not [string]::IsNullOrEmpty([string]$def.Owner)) { [string]$def.Owner } elseif ($target.PSObject.Properties['Class'] -and -not [string]::IsNullOrEmpty([string]$target.Class)) { [string]$target.Class } elseif ($target.PSObject.Properties['BoundThis'] -and $null -ne $target.BoundThis) { [string]$target.BoundThis.Class } else { '' }
                            $self.Props['name'] = To-PhpBytes ($(if ($fnClsOwn.Length -gt 0) { $fnClsOwn + '::' + [string]$target.Name } else { [string]$target.Name }))
                        }
                    } elseif (Is-PhpStringValue $target) {
                        $fnName = (Get-PhpHostText $target).TrimStart('\')
                        if ($state.Functions.ContainsKey($fnName)) {
                            $def = $state.Functions[$fnName]
                            $self.Props['name'] = To-PhpBytes ([string]$def.Name)
                        } elseif ($phpBuiltinNames.Contains($fnName) -or (Test-PhpNativeFunction $fnName)) {
                            $def = Get-PhpBuiltinSignatureDef $fnName
                            if ($null -eq $def) { $def = [pscustomobject]@{ Kind='functiondef'; Name=(ConvertTo-PhpAsciiLower $fnName); Params=@(); ReturnType=''; Attributes=@(); IsInternal=$true } }
                            $self.Props['name'] = To-PhpBytes ([string]$def.Name)
                        } else {
                            Throw-PhpError 'ReflectionException' ('Function ' + $fnName + '() does not exist')
                        }
                    } else {
                        Throw-PhpError 'TypeError' 'ReflectionFunction::__construct(): Argument #1 ($function) must be of type Closure|string'
                    }
                    $self | Add-Member -NotePropertyName TargetDef -NotePropertyValue $def -Force
                    $self | Add-Member -NotePropertyName TargetClosure -NotePropertyValue $closureObj -Force
                    return $null
                }
                'ReflectionFunction::isClosure' {
                    return ($null -ne $self.TargetClosure)
                }
                'ReflectionFunction::getShortName' {
                    if ($null -ne $self.TargetClosure -and $self.TargetClosure.PhpType -ceq 'closure') {
                        return $self.Props['name']
                    }
                    $fnFull = Get-PhpHostText $self.Props['name']
                    $bsIdx = $fnFull.LastIndexOf('\')
                    if ($bsIdx -ge 0) { return (To-PhpBytes $fnFull.Substring($bsIdx + 1)) }
                    return (To-PhpBytes $fnFull)
                }
                'ReflectionFunction::getNamespaceName' {
                    if ($null -ne $self.TargetClosure -and $self.TargetClosure.PhpType -ceq 'closure') {
                        return (To-PhpBytes '')
                    }
                    $fnFull = Get-PhpHostText $self.Props['name']
                    $bsIdx = $fnFull.LastIndexOf('\')
                    if ($bsIdx -ge 0) { return (To-PhpBytes $fnFull.Substring(0, $bsIdx)) }
                    return (To-PhpBytes '')
                }
                'ReflectionFunction::inNamespace' {
                    if ($null -ne $self.TargetClosure -and $self.TargetClosure.PhpType -ceq 'closure') {
                        return $false
                    }
                    $fnFull = Get-PhpHostText $self.Props['name']
                    return ($fnFull.IndexOf('\') -ge 0)
                }
                'ReflectionFunction::getClosure' {
                    if ($null -ne $self.TargetClosure) { return $self.TargetClosure }
                    return (Register-PhpTrackedCallable ([pscustomobject]@{
                        PhpType='first_class_callable'; Id=(New-PhpObjectId); Mode='function'
                        Name=(Get-PhpHostText $self.Props['name']); ScopeClass=''; CalledClass=''
                    }))
                }
                'ReflectionFunction::isGenerator' {
                    return ($null -ne $self.TargetDef -and [bool]$self.TargetDef.PSObject.Properties['IsGenerator'] -and [bool]$self.TargetDef.IsGenerator)
                }
                'ReflectionFunction::isDeprecated' {
                    return ($null -ne $self.TargetDef -and $self.TargetDef.PSObject.Properties['Attributes'] -and (Test-PhpHasAttrName $self.TargetDef.Attributes 'Deprecated'))
                }
                'ReflectionFunction::getNumberOfParameters' {
                    return [long]@($self.TargetDef.Params).Count
                }
                'ReflectionFunction::getNumberOfRequiredParameters' {
                    $req = [long]0
                    foreach ($p in @($self.TargetDef.Params)) {
                        $isOpt = ($null -ne $p.Default -or ($p.PSObject.Properties['Optional'] -and [bool]$p.Optional) -or [bool]$p.Variadic)
                        if (-not $isOpt) { $req++ }
                    }
                    return $req
                }
                'ReflectionFunction::getParameters' {
                    $out = New-PhpArray
                    $pos = [long]0
                    $fnScope = if ($null -ne $self.TargetClosure -and $self.TargetClosure.PSObject.Properties['ScopeClass'] -and -not [string]::IsNullOrEmpty([string]$self.TargetClosure.ScopeClass)) {
                        [string]$self.TargetClosure.ScopeClass
                    } elseif ($null -ne $self.TargetClosure -and $self.TargetClosure.PSObject.Properties['ClassContext'] -and $null -ne $self.TargetClosure.ClassContext) {
                        [string]$self.TargetClosure.ClassContext
                    } else { '' }
                    foreach ($p in @($self.TargetDef.Params)) {
                        $rp = [pscustomobject]@{
                            PhpType='object'; Id=(New-PhpObjectId); Class='ReflectionParameter'
                            Props=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                            ParamDef=$p; Position=$pos; ScopeClass=$fnScope
                        }
                        $rp.Props['name'] = To-PhpBytes ([string]$p.Name)
                        if (-not $state.ParsingInternalPrelude) { [void]$state.TrackedObjects.Add($rp) }
                        Set-PhpArrayItem $out $null $rp $true
                        $pos++
                    }
                    return $out
                }
                'ReflectionFunction::hasReturnType' {
                    return (-not [string]::IsNullOrEmpty([string]$self.TargetDef.ReturnType))
                }
                'ReflectionFunction::getReturnType' {
                    return (New-PhpReflectionNamedType ([string]$self.TargetDef.ReturnType))
                }
                'ReflectionFunction::getDocComment' {
                    $saveComments = if ($state.Ini.ContainsKey('opcache.save_comments')) { [string]$state.Ini['opcache.save_comments'] } else { '1' }
                    if ($saveComments -in @('0','false','off','no','')) { return $false }
                    $doc = if ($null -ne $self.TargetDef -and $self.TargetDef.PSObject.Properties['DocComment']) { [string]$self.TargetDef.DocComment } else { '' }
                    if ([string]::IsNullOrEmpty($doc)) { return $false }
                    return (To-PhpBytes $doc)
                }
                'ReflectionFunction::getAttributes' {
                    $attrs = if ($self.TargetDef.PSObject.Properties['Attributes']) { $self.TargetDef.Attributes } else { @() }
                    $filter = if ($evalArgs.Count -ge 3) { $evalArgs[2] } else { $null }
                    $flags = if ($evalArgs.Count -ge 4) { [long]$evalArgs[3] } else { [long]0 }
                    $fnScope = if ($null -ne $self.TargetClosure -and $null -ne $self.TargetClosure.ClassContext) { [string]$self.TargetClosure.ClassContext } else { '' }
                    $fnCallableNm = if ($null -ne $self.TargetClosure) {
                        Get-PhpClosureDisplayName $self.TargetClosure $self.TargetDef
                    } elseif ($null -ne $self.TargetDef -and $self.TargetDef.PSObject.Properties['Name'] -and -not [string]::IsNullOrEmpty([string]$self.TargetDef.Name)) {
                        [string]$self.TargetDef.Name
                    } else {
                        Get-PhpHostText $self.Props['name']
                    }
                    return (Build-PhpReflectionAttributes $attrs $filter $flags $fnScope 'function' '' $fnCallableNm 'ReflectionFunctionAbstract')
                }
                'ReflectionFunction::getClosureScopeClass' {
                    $tc = $self.TargetClosure
                    $sc = ''
                    if ($null -ne $tc) {
                        if ($tc.PhpType -ceq 'first_class_callable' -and $tc.PSObject.Properties['ScopeClass']) {
                            $sc = [string]$tc.ScopeClass
                        } elseif ($tc.PSObject.Properties['ClassContext'] -and $null -ne $tc.ClassContext) {
                            $sc = [string]$tc.ClassContext
                        }
                    }
                    if ([string]::IsNullOrEmpty($sc)) { return $null }
                    return (Invoke-PhpExpr ([pscustomobject]@{ Kind='new'; Name='ReflectionClass'; Args=@([pscustomobject]@{ Kind='literal'; Value=(To-PhpBytes $sc) }) }))
                }
                'ReflectionFunction::getClosureCalledClass' {
                    $tc = $self.TargetClosure
                    $cc = ''
                    if ($null -ne $tc) {
                        if ($tc.PhpType -ceq 'first_class_callable' -and $tc.PSObject.Properties['CalledClass']) {
                            $cc = [string]$tc.CalledClass
                        } elseif ($tc.PSObject.Properties['BoundThis'] -and $null -ne $tc.BoundThis -and (Is-PhpObject $tc.BoundThis)) {
                            $cc = [string]$tc.BoundThis.Class
                        } elseif ($tc.PSObject.Properties['ClassContext'] -and $null -ne $tc.ClassContext) {
                            $cc = [string]$tc.ClassContext
                        }
                    }
                    if ([string]::IsNullOrEmpty($cc)) { return $null }
                    return (Invoke-PhpExpr ([pscustomobject]@{ Kind='new'; Name='ReflectionClass'; Args=@([pscustomobject]@{ Kind='literal'; Value=(To-PhpBytes $cc) }) }))
                }
                'ReflectionFunction::getClosureThis' {
                    $tc = $self.TargetClosure
                    if ($null -ne $tc -and $tc.PSObject.Properties['BoundThis'] -and $null -ne $tc.BoundThis -and (Is-PhpObject $tc.BoundThis)) {
                        return $tc.BoundThis
                    }
                    return $null
                }
                'ReflectionFunction::__toString' {
                    $def = $self.TargetDef
                    $tc = $self.TargetClosure
                    $isClos = ($null -ne $tc)
                    $isInternal = ($null -ne $def -and $def.PSObject.Properties['IsInternal'] -and [bool]$def.IsInternal)
                    $kindHdr = if ($isClos) { 'Closure' } else { 'Function' }
                    $origKind = if ($isInternal) { '<internal>' } else { '<user>' }
                    $fnNameStr = Get-PhpHostText $self.Props['name']
                    $sbRf = [System.Text.StringBuilder]::new()
                    [void]$sbRf.Append($kindHdr + ' [ ' + $origKind + ' function ' + $fnNameStr + " ] {`n")
                    if (-not $isInternal -and $null -ne $def -and $def.PSObject.Properties['DefinitionLine'] -and [long]$def.DefinitionLine -gt 0) {
                        $srcP = if ($def.PSObject.Properties['SourcePath'] -and -not [string]::IsNullOrEmpty([string]$def.SourcePath)) { [string]$def.SourcePath } else { [string]$state.ScriptName }
                        $ln = [long]$def.DefinitionLine
                        [void]$sbRf.Append("  @@ " + $srcP + " " + $ln + " - " + $ln + "`n")
                    }
                    [object[]]$ps = @(if ($null -ne $def -and $null -ne $def.Params) { $def.Params })
                    $hasFnRet = ($null -ne $def -and $def.PSObject.Properties['ReturnType'] -and -not [string]::IsNullOrEmpty([string]$def.ReturnType))
                    if ($ps.Count -gt 0 -or $hasFnRet) {
                        [void]$sbRf.Append("`n  - Parameters [" + $ps.Count + "] {`n")
                        for ($pi = 0; $pi -lt $ps.Count; $pi++) {
                            [void]$sbRf.Append("    " + (Format-PhpReflectionParameterLine $ps[$pi] $pi) + "`n")
                        }
                        [void]$sbRf.Append("  }`n")
                    }
                    if ($hasFnRet) {
                        [void]$sbRf.Append("  - Return [ " + (Get-PhpDeclaredTypeDisplay ([string]$def.ReturnType)) + " ]`n")
                    }
                    [void]$sbRf.Append("}`n")
                    return (To-PhpBytes $sbRf.ToString())
                }
                'ReflectionFunction::invoke' {
                    $passedArr = $evalArgs[2]
                    $vals = if (Is-PhpArray $passedArr) { Get-PhpCallbackArrayArguments $passedArr } else { @() }
                    if ($null -ne $self.TargetClosure -and $self.TargetClosure.PhpType -ceq 'first_class_callable') {
                        return (Invoke-PhpValueCallable $self.TargetClosure $vals)
                    }
                    if ($null -ne $self.TargetClosure) {
                        return (Invoke-PhpCallable $self.TargetDef $vals $self.TargetClosure.BoundThis '' $self.TargetClosure)
                    }
                    if ($null -ne $self.TargetDef -and $self.TargetDef.PSObject.Properties['IsInternal'] -and [bool]$self.TargetDef.IsInternal) {
                        return (Invoke-PhpFunction ([string]$self.TargetDef.Name) $vals)
                    }
                    return (Invoke-PhpCallable $self.TargetDef $vals $null)
                }
                'ReflectionMethod::__construct' {
                    $first = $evalArgs[2]
                    $second = if ($evalArgs.Count -ge 4) { $evalArgs[3] } else { $null }
                    $className = ''
                    $methodName = ''
                    if ($null -eq $second -and (Is-PhpStringValue $first)) {
                        $text = Get-PhpHostText $first
                        $split = $text.IndexOf('::')
                        if ($split -gt 0) {
                            $className = $text.Substring(0, $split).TrimStart('\')
                            $methodName = $text.Substring($split + 2)
                        }
                    } else {
                        if ($null -ne $first -and $first -is [pscustomobject] -and $first.PSObject.Properties['PhpType'] -and $first.PhpType -in @('closure','first_class_callable')) {
                            if (Is-PhpStringValue $second) { $methodName = Get-PhpHostText $second }
                            if (Test-PhpNameEqual $methodName '__invoke') {
                                $cDef = if ($first.PhpType -ceq 'closure') { $first.Definition } else { Get-PhpFccSignatureDef $first }
                                if ($null -eq $cDef) {
                                    $cDef = [pscustomobject]@{ Kind='functiondef'; Name='__invoke'; Owner='Closure'; Params=@(); ReturnType=''; ReturnByRef=$false; Attributes=@(); IsInternal=$true }
                                }
                                $self.Props['name'] = To-PhpBytes '__invoke'
                                $self.Props['class'] = To-PhpBytes 'Closure'
                                $self | Add-Member -NotePropertyName TargetDef -NotePropertyValue $cDef -Force
                                $self | Add-Member -NotePropertyName TargetClosure -NotePropertyValue $first -Force
                                return $null
                            }
                            $className = 'Closure'
                        } elseif (Is-PhpObject $first) { $className = [string]$first.Class }
                        elseif (Is-PhpStringValue $first) { $className = (Get-PhpHostText $first).TrimStart('\') }
                        if (Is-PhpStringValue $second) { $methodName = Get-PhpHostText $second }
                    }
                    if ($phpPreludeTriggers.Contains($className)) { Ensure-PhpPrelude }
                    if ($className -ine 'stdClass' -and -not $state.Classes.ContainsKey($className) -and -not $state.Interfaces.ContainsKey($className) -and -not $state.Traits.ContainsKey($className)) {
                        [void](Invoke-PhpAutoload $className)
                    }
                    if ($className -ine 'stdClass' -and -not $state.Classes.ContainsKey($className) -and -not $state.Interfaces.ContainsKey($className) -and -not $state.Traits.ContainsKey($className)) {
                        Throw-PhpError 'ReflectionException' ('Class "' + $className + '" does not exist')
                    }
                    $def = $null
                    if ($state.Interfaces.ContainsKey($className)) {
                        if ($state.Interfaces[$className].Methods.ContainsKey($methodName)) {
                            $def = $state.Interfaces[$className].Methods[$methodName]
                        }
                    } elseif ($state.Traits.ContainsKey($className)) {
                        foreach ($tm in @($state.Traits[$className].Methods)) {
                            if (Test-PhpNameEqual ([string]$tm.Name) $methodName) { $def = $tm; break }
                        }
                    } else {
                        $def = Find-OptionalPhpMethod $className $methodName
                    }
                    if ($null -eq $def) {
                        Throw-PhpError 'ReflectionException' ('Method ' + $className + '::' + $methodName + '() does not exist')
                    }
                    $self.Props['name'] = To-PhpBytes ([string]$def.Name)
                    $self.Props['class'] = To-PhpBytes ([string]$def.Owner)
                    $self | Add-Member -NotePropertyName TargetDef -NotePropertyValue $def -Force
                    return $null
                }
                'ReflectionMethod::getDeclaringClass' {
                    return (Invoke-PhpExpr ([pscustomobject]@{
                        Kind='new'; Name='ReflectionClass'
                        Args=@([pscustomobject]@{Kind='literal'; Value=(To-PhpBytes ([string]$self.TargetDef.Owner))})
                    }))
                }
                'ReflectionMethod::isPublic' { return ([string]$self.TargetDef.Visibility -ceq 'public') }
                'ReflectionMethod::isProtected' { return ([string]$self.TargetDef.Visibility -ceq 'protected') }
                'ReflectionMethod::isPrivate' { return ([string]$self.TargetDef.Visibility -ceq 'private') }
                'ReflectionMethod::isStatic' { return [bool]$self.TargetDef.Static }
                'ReflectionMethod::isAbstract' { return [bool]$self.TargetDef.Abstract }
                'ReflectionMethod::isFinal' { return [bool]$self.TargetDef.Final }
                'ReflectionMethod::isConstructor' { return (Test-PhpNameEqual ([string]$self.TargetDef.Name) '__construct') }
                'ReflectionMethod::isGenerator' { return ([bool]$self.TargetDef.PSObject.Properties['IsGenerator'] -and [bool]$self.TargetDef.IsGenerator) }
                'ReflectionMethod::isDeprecated' {
                    return ($null -ne $self.TargetDef -and $self.TargetDef.PSObject.Properties['Attributes'] -and (Test-PhpHasAttrName $self.TargetDef.Attributes 'Deprecated'))
                }
                'ReflectionMethod::getNumberOfParameters' { return [long]@($self.TargetDef.Params).Count }
                'ReflectionMethod::getNumberOfRequiredParameters' {
                    $req = [long]0
                    foreach ($p in @($self.TargetDef.Params)) {
                        if ($null -eq $p.Default -and -not $p.Variadic) { $req++ }
                    }
                    return $req
                }
                'ReflectionMethod::getParameters' {
                    $out = New-PhpArray
                    $pos = [long]0
                    $mScope = if ($self.TargetDef.PSObject.Properties['Owner']) { [string]$self.TargetDef.Owner } else { '' }
                    $mPropName = if ($self.TargetDef.PSObject.Properties['PropertyHookName']) { [string]$self.TargetDef.PropertyHookName } else { '' }
                    foreach ($p in @($self.TargetDef.Params)) {
                        $rp = [pscustomobject]@{
                            PhpType='object'; Id=(New-PhpObjectId); Class='ReflectionParameter'
                            Props=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                            ParamDef=$p; Position=$pos; ScopeClass=$mScope; PropertyName=$mPropName
                        }
                        $rp.Props['name'] = To-PhpBytes ([string]$p.Name)
                        if (-not $state.ParsingInternalPrelude) { [void]$state.TrackedObjects.Add($rp) }
                        Set-PhpArrayItem $out $null $rp $true
                        $pos++
                    }
                    return $out
                }
                'ReflectionMethod::hasReturnType' { return (-not [string]::IsNullOrEmpty([string]$self.TargetDef.ReturnType)) }
                'ReflectionMethod::getReturnType' { return (New-PhpReflectionNamedType ([string]$self.TargetDef.ReturnType)) }
                'ReflectionMethod::getDocComment' {
                    $saveComments = if ($state.Ini.ContainsKey('opcache.save_comments')) { [string]$state.Ini['opcache.save_comments'] } else { '1' }
                    if ($saveComments -in @('0','false','off','no','')) { return $false }
                    $doc = if ($null -ne $self.TargetDef -and $self.TargetDef.PSObject.Properties['DocComment']) { [string]$self.TargetDef.DocComment } else { '' }
                    if ([string]::IsNullOrEmpty($doc)) { return $false }
                    return (To-PhpBytes $doc)
                }
                'SplFixedArray::__wakeup' {
                    Write-PhpDiagnostic 8192 'Method SplFixedArray::__wakeup() is deprecated since 8.4, this method is obsolete, as serialization hooks are provided by __unserialize() and __serialize()'
                    $dataCnt = if ($self.Props.ContainsKey('data') -and (Is-PhpArray $self.Props['data'])) { [long]$self.Props['data'].Items.Count } else { [long]0 }
                    $propCnt = if ($null -ne $self.Props) { [long]$self.Props.Count } else { [long]0 }
                    $sfCnt = [Math]::Max($dataCnt, $propCnt)
                    if ($sfCnt -gt 0 -and $state.MemoryLimitBytes -ge 0) {
                        Add-PhpMemoryAllocation ($sfCnt * [long]32)
                    }
                    if ($self.Props.ContainsKey('data') -and (Is-PhpArray $self.Props['data'])) {
                        $self.Props['size'] = $dataCnt
                    }
                    return $null
                }
                'ReflectionMethod::getAttributes' {
                    $attrs = if ($self.TargetDef.PSObject.Properties['Attributes']) { $self.TargetDef.Attributes } else { @() }
                    $filter = if ($evalArgs.Count -ge 3) { $evalArgs[2] } else { $null }
                    $flags = if ($evalArgs.Count -ge 4) { [long]$evalArgs[3] } else { [long]0 }
                    $mScope = if ($self.TargetDef.PSObject.Properties['Owner']) { [string]$self.TargetDef.Owner } else { '' }
                    $mPropName = if ($self.TargetDef.PSObject.Properties['PropertyHookName']) { [string]$self.TargetDef.PropertyHookName } else { '' }
                    $mTargetKind = if ($self.TargetDef.PSObject.Properties['IsPropertyHook'] -and [bool]$self.TargetDef.IsPropertyHook) { 'property_hook' } else { 'method' }
                    $mCallableNm = if ($mScope.Length -gt 0) { (Format-PhpClassDisplayName $mScope) + '::' + [string]$self.TargetDef.Name } else { [string]$self.TargetDef.Name }
                    return (Build-PhpReflectionAttributes $attrs $filter $flags $mScope $mTargetKind $mPropName $mCallableNm 'ReflectionFunctionAbstract')
                }
                'ReflectionMethod::__toString' {
                    $def = $self.TargetDef
                    $isInternal = ($null -ne $def -and $def.PSObject.Properties['IsInternal'] -and [bool]$def.IsInternal)
                    $origKind = if ($isInternal) { 'internal' } else { 'user' }
                    $mTagParts = [System.Collections.Generic.List[string]]::new()
                    [void]$mTagParts.Add($origKind)
                    if ($null -ne $def -and [string]$def.Name -ieq '__construct') { [void]$mTagParts.Add('ctor') }
                    $mModifiers = [System.Collections.Generic.List[string]]::new()
                    if ($def.PSObject.Properties['Final'] -and [bool]$def.Final) { [void]$mModifiers.Add('final') }
                    if ($def.PSObject.Properties['Abstract'] -and [bool]$def.Abstract) { [void]$mModifiers.Add('abstract') }
                    if ($def.PSObject.Properties['Static'] -and [bool]$def.Static) { [void]$mModifiers.Add('static') }
                    $mVis = if ($def.PSObject.Properties['Visibility'] -and -not [string]::IsNullOrEmpty([string]$def.Visibility)) { [string]$def.Visibility } else { 'public' }
                    [void]$mModifiers.Add($mVis)
                    $sbRm = [System.Text.StringBuilder]::new()
                    [void]$sbRm.Append('Method [ <' + ($mTagParts -join ', ') + '> ' + ($mModifiers -join ' ') + ' method ' + [string]$def.Name + " ] {`n")
                    $mOwner = if ($def.PSObject.Properties['Owner']) { [string]$def.Owner } else { '' }
                    if (-not $isInternal -and $null -ne $def -and $def.PSObject.Properties['DefinitionLine'] -and [long]$def.DefinitionLine -gt 0) {
                        $mSrc = if ($def.PSObject.Properties['SourcePath'] -and -not [string]::IsNullOrEmpty([string]$def.SourcePath)) {
                            [string]$def.SourcePath
                        } elseif ($mOwner.Length -gt 0 -and $state.Classes.ContainsKey($mOwner) -and $state.Classes[$mOwner].PSObject.Properties['SourcePath']) {
                            [string]$state.Classes[$mOwner].SourcePath
                        } elseif ($mOwner.Length -gt 0 -and $state.Interfaces.ContainsKey($mOwner) -and $state.Interfaces[$mOwner].PSObject.Properties['SourcePath']) {
                            [string]$state.Interfaces[$mOwner].SourcePath
                        } elseif ($mOwner.Length -gt 0 -and $state.Traits.ContainsKey($mOwner) -and $state.Traits[$mOwner].PSObject.Properties['SourcePath']) {
                            [string]$state.Traits[$mOwner].SourcePath
                        } else { [string]$state.ScriptName }
                        $ln = [long]$def.DefinitionLine
                        $endLn = if ($def.PSObject.Properties['EndLine'] -and [long]$def.EndLine -ge $ln) { [long]$def.EndLine } else { $ln }
                        [void]$sbRm.Append("  @@ " + $mSrc + " " + $ln + " - " + $endLn + "`n")
                    }
                    [object[]]$ps = @(if ($null -ne $def -and $null -ne $def.Params) { $def.Params })
                    $hasRmRet = ($null -ne $def -and $def.PSObject.Properties['ReturnType'] -and -not [string]::IsNullOrEmpty([string]$def.ReturnType))
                    if ($ps.Count -gt 0 -or $hasRmRet) {
                        [void]$sbRm.Append("`n  - Parameters [" + $ps.Count + "] {`n")
                        for ($pi = 0; $pi -lt $ps.Count; $pi++) {
                            [void]$sbRm.Append("    " + (Format-PhpReflectionParameterLine $ps[$pi] $pi) + "`n")
                        }
                        [void]$sbRm.Append("  }`n")
                    }
                    if ($hasRmRet) {
                        [void]$sbRm.Append("  - Return [ " + (Get-PhpDeclaredTypeDisplay ([string]$def.ReturnType)) + " ]`n")
                    }
                    [void]$sbRm.Append("}`n")
                    return (To-PhpBytes $sbRm.ToString())
                }
                'ReflectionMethod::getClosure' {
                    if ($self.PSObject.Properties['TargetClosure'] -and $null -ne $self.TargetClosure) {
                        return $self.TargetClosure
                    }
                    $objArg = if ($evalArgs.Count -ge 3) { $evalArgs[2] } else { $null }
                    $mDef = $self.TargetDef
                    if ([bool]$mDef.Static) {
                        return (Register-PhpTrackedCallable ([pscustomobject]@{
                            PhpType='first_class_callable'; Id=(New-PhpObjectId); Mode='static'
                            Class=[string]$mDef.Owner; Name=[string]$mDef.Name
                            ScopeClass=[string]$mDef.Owner; CalledClass=[string]$mDef.Owner; MethodDef=$mDef
                        }))
                    }
                    if ($null -eq $objArg) {
                        Throw-PhpError 'ValueError' 'ReflectionMethod::getClosure(): Argument #1 ($object) cannot be null for non-static method'
                    }
                    return (Register-PhpTrackedCallable ([pscustomobject]@{
                        PhpType='first_class_callable'; Id=(New-PhpObjectId); Mode='method'
                        BoundThis=$objArg; Name=[string]$mDef.Name
                        ScopeClass=[string]$mDef.Owner; CalledClass=[string]$objArg.Class; MethodDef=$mDef
                    }))
                }
                'ReflectionMethod::invoke' {
                    $targetObj = $evalArgs[2]
                    $passedArr = $evalArgs[3]
                    $vals = if (Is-PhpArray $passedArr) { Get-PhpCallbackArrayArguments $passedArr } else { @() }
                    $def = $self.TargetDef
                    $receiver = if ($def.Static) { $null } else { $targetObj }
                    $prevNextIntFrame = [bool]$state.NextCallbackInternalFrame
                    $state.NextCallbackInternalFrame = $true
                    try {
                        return (Invoke-PhpCallable $def $vals $receiver ([string]$def.Owner))
                    } finally {
                        $state.NextCallbackInternalFrame = $prevNextIntFrame
                    }
                }
                'ReflectionProperty::__construct' {
                    $first = $evalArgs[2]
                    $propName = Get-PhpHostText $evalArgs[3]
                    $passedObj = if (Is-PhpObject $first) { $first } else { $null }
                    $className = if ($null -ne $passedObj) { [string]$passedObj.Class } else { (Get-PhpHostText $first).TrimStart('\') }
                    if ($phpPreludeTriggers.Contains($className)) { Ensure-PhpPrelude }
                    if ($className -ine 'stdClass' -and -not $state.Classes.ContainsKey($className) -and -not $state.Traits.ContainsKey($className)) {
                        [void](Invoke-PhpAutoload $className)
                    }
                    if ($className -ine 'stdClass' -and -not $state.Classes.ContainsKey($className) -and -not $state.Traits.ContainsKey($className)) {
                        Throw-PhpError 'ReflectionException' ('Class "' + $className + '" does not exist')
                    }
                    $propDef = $null
                    if ($state.Traits.ContainsKey($className)) {
                        $trObj = $state.Traits[$className]
                        $trOwner = [string]$trObj.Name
                        foreach ($tp in @($trObj.Properties)) {
                            if (Test-PhpRawNameEqual $tp.Name $propName) {
                                if (-not $tp.PSObject.Properties['Owner'] -or [string]::IsNullOrEmpty([string]$tp.Owner)) {
                                    $tp | Add-Member -NotePropertyName Owner -NotePropertyValue $trOwner -Force
                                }
                                $propDef = $tp; break
                            }
                        }
                    } elseif ($className -ine 'stdClass') {
                        foreach ($cls in (Get-PhpClassChain $className)) {
                            $isOwnCls = ($cls.Name -ieq $className)
                            foreach ($cp in $cls.Properties) {
                                if ((Test-PhpRawNameEqual $cp.Name $propName) -and ($isOwnCls -or $cp.Visibility -cne 'private')) {
                                    $propDef = $cp; break
                                }
                            }
                            if ($null -ne $propDef) { break }
                        }
                    }
                    if ($null -eq $propDef) {
                        if ($null -ne $passedObj) {
                            $realFirst = Resolve-PhpRealObject $passedObj
                            $hasDyn = if ($realFirst.Props -is [System.Collections.Specialized.OrderedDictionary]) { $realFirst.Props.Contains($propName) } else { $realFirst.Props.ContainsKey($propName) }
                            if ($hasDyn) {
                                $dynDef = [pscustomobject]@{
                                    Name = $propName; Default = $null; Visibility = 'public'; SetVisibility = ''
                                    Static = $false; Owner = $className; TypeName = ''; Readonly = $false
                                    GetHook = $null; SetHook = $null; HookBacked = $true; Attributes = @(); Promoted = $false
                                    IsDynamic = $true
                                }
                                $self.Props['name'] = To-PhpBytes $propName
                                $self.Props['class'] = To-PhpBytes $className
                                $self | Add-Member -NotePropertyName TargetProp -NotePropertyValue $dynDef -Force
                                return $null
                            }
                        }
                        Throw-PhpError 'ReflectionException' ('Property ' + (Format-PhpClassDisplayName $className) + '::$' + $propName + ' does not exist')
                    }
                    $self.Props['name'] = To-PhpBytes ([string]$propDef.Name)
                    $self.Props['class'] = To-PhpBytes ([string]$propDef.Owner)
                    $self | Add-Member -NotePropertyName TargetProp -NotePropertyValue $propDef -Force
                    return $null
                }
                'ReflectionProperty::getDeclaringClass' {
                    return (Invoke-PhpExpr ([pscustomobject]@{
                        Kind='new'; Name='ReflectionClass'
                        Args=@([pscustomobject]@{Kind='literal'; Value=(To-PhpBytes ([string]$self.TargetProp.Owner))})
                    }))
                }
                'ReflectionProperty::isPublic' { return ([string]$self.TargetProp.Visibility -ceq 'public') }
                'ReflectionProperty::isProtected' { return ([string]$self.TargetProp.Visibility -ceq 'protected') }
                'ReflectionProperty::isPrivate' { return ([string]$self.TargetProp.Visibility -ceq 'private') }
                'ReflectionProperty::isStatic' { return [bool]$self.TargetProp.Static }
                'ReflectionProperty::isReadOnly' { return [bool]$self.TargetProp.Readonly }
                'ReflectionProperty::isPromoted' { return ([bool]$self.TargetProp.PSObject.Properties['Promoted'] -and [bool]$self.TargetProp.Promoted) }
                'ReflectionProperty::isDynamic' { return ([bool]$self.TargetProp.PSObject.Properties['IsDynamic'] -and [bool]$self.TargetProp.IsDynamic) }
                'ReflectionProperty::isVirtual' { return [bool](Test-PhpPropertyIsVirtual $self.TargetProp) }
                'ReflectionProperty::isAbstract' { return [bool]($self.TargetProp.PSObject.Properties['Abstract'] -and [bool]$self.TargetProp.Abstract) }
                'ReflectionProperty::isFinal' { return [bool]($self.TargetProp.PSObject.Properties['Final'] -and [bool]$self.TargetProp.Final) }
                'ReflectionProperty::hasHooks' {
                    $p = $self.TargetProp
                    return [bool](($p.PSObject.Properties['GetHook'] -and $null -ne $p.GetHook) -or ($p.PSObject.Properties['SetHook'] -and $null -ne $p.SetHook))
                }
                'ReflectionProperty::hasHook' {
                    $p = $self.TargetProp
                    $hkKey = Get-PhpPropertyHookTypeKey $evalArgs[2]
                    if ($hkKey -ceq 'get') { return [bool]($p.PSObject.Properties['GetHook'] -and $null -ne $p.GetHook) }
                    if ($hkKey -ceq 'set') { return [bool]($p.PSObject.Properties['SetHook'] -and $null -ne $p.SetHook) }
                    return $false
                }
                'ReflectionProperty::getHooks' {
                    $p = $self.TargetProp
                    $out = New-PhpArray
                    if ($p.Owner -ceq 'XMLReader' -and (Test-PhpPropertyIsVirtual $p)) {
                        return $out
                    }
                    if ($p.PSObject.Properties['GetHook'] -and $null -ne $p.GetHook) {
                        Set-PhpArrayItem $out (To-PhpBytes 'get') (New-PhpReflectionHookMethod $p $p.GetHook 'get') $false
                    }
                    if ($p.PSObject.Properties['SetHook'] -and $null -ne $p.SetHook) {
                        Set-PhpArrayItem $out (To-PhpBytes 'set') (New-PhpReflectionHookMethod $p $p.SetHook 'set') $false
                    }
                    return $out
                }
                'ReflectionProperty::getSettableType' {
                    $p = $self.TargetProp
                    if ($p.Owner -ceq 'XMLReader' -and (Test-PhpPropertyIsVirtual $p)) {
                        return (New-PhpReflectionNamedType ([string]$p.TypeName))
                    }
                    if ($p.PSObject.Properties['SetHook'] -and $null -ne $p.SetHook) {
                        $sParams = @($p.SetHook.Params)
                        if ($sParams.Count -ge 1 -and -not [string]::IsNullOrEmpty([string]$sParams[0].TypeName)) {
                            return (New-PhpReflectionNamedType ([string]$sParams[0].TypeName))
                        }
                    }
                    if (Test-PhpPropertyIsVirtual $p) { return $null }
                    return (New-PhpReflectionNamedType ([string]$p.TypeName))
                }
                'ReflectionProperty::getRawValue' {
                    $p = $self.TargetProp
                    $obj = $evalArgs[2]
                    if (-not (Is-PhpObject $obj) -or -not (Test-PhpInstanceOf $obj.Class ([string]$p.Owner))) {
                        Throw-PhpError 'ReflectionException' ('Given object is not an instance of the class this property was declared in')
                    }
                    if ($p.Owner -ceq 'XMLReader' -and (Test-PhpPropertyIsVirtual $p)) {
                        return (Invoke-PhpPropertyHook $obj $p 'get')
                    }
                    $declArg = if ($p.PSObject.Properties['IsDynamic'] -and [bool]$p.IsDynamic) { $null } else { $p }
                    $rObj = Ensure-PhpPropertyTargetReady $obj $declArg ([string]$p.Name) 'read'
                    $st = Get-PhpObjectPropertyStorage $rObj $declArg ([string]$p.Name)
                    $rawPres = if ($st.Store -is [System.Collections.Specialized.OrderedDictionary]) { $st.Store.Contains($st.Key) } else { $st.Store.ContainsKey($st.Key) }
                    if (-not $rawPres -or (Test-PhpTypedCellUninitialized $st.Store[$st.Key] $st.Store $st.Key)) {
                        if (-not [string]::IsNullOrEmpty([string]$p.TypeName)) {
                            Throw-PhpError 'Error' ('Typed property ' + (Format-PhpClassDisplayName $p.Owner) + '::$' + $p.Name + ' must not be accessed before initialization')
                        }
                        return $null
                    }
                    $v = $st.Store[$st.Key]
                    if (Is-PhpRefCell $v) { return $v.Value }
                    return $v
                }
                'ReflectionProperty::getHook' {
                    $p = $self.TargetProp
                    $hkKey = Get-PhpPropertyHookTypeKey $evalArgs[2]
                    $hk = if ($hkKey -ceq 'get' -and $p.PSObject.Properties['GetHook']) { $p.GetHook } elseif ($hkKey -ceq 'set' -and $p.PSObject.Properties['SetHook']) { $p.SetHook } else { $null }
                    if ($null -eq $hk) { return $null }
                    return (New-PhpReflectionHookMethod $p $hk $hkKey)
                }
                'ReflectionProperty::hasType' { return (-not [string]::IsNullOrEmpty([string]$self.TargetProp.TypeName)) }
                'ReflectionProperty::getType' { return (New-PhpReflectionNamedType ([string]$self.TargetProp.TypeName)) }
                'ReflectionProperty::hasDefaultValue' {
                    $p = $self.TargetProp
                    if ($p.PSObject.Properties['IsDynamic'] -and [bool]$p.IsDynamic) { return $false }
                    if (Test-PhpPropertyIsVirtual $p) { return $false }
                    if ($null -ne $p.Default) { return $true }
                    return ([string]::IsNullOrEmpty([string]$p.TypeName))
                }
                'ReflectionProperty::getDefaultValue' {
                    $p = $self.TargetProp
                    if (Test-PhpPropertyIsVirtual $p) {
                        Write-PhpDiagnostic 8192 'ReflectionProperty::getDefaultValue() for a property without a default value is deprecated, use ReflectionProperty::hasDefaultValue() to check if the default value exists'
                        return $null
                    }
                    if ($null -eq $p.Default) {
                        if (-not [string]::IsNullOrEmpty([string]$p.TypeName)) {
                            Write-PhpDiagnostic 8192 'ReflectionProperty::getDefaultValue() for a property without a default value is deprecated, use ReflectionProperty::hasDefaultValue() to check if the default value exists'
                        }
                        return $null
                    }
                    return (Invoke-PhpExpr $p.Default)
                }
                'ReflectionProperty::isInitialized' {
                    $p = $self.TargetProp
                    if ($p.Static) {
                        Ensure-PhpClassStaticsInitialized ([string]$p.Owner)
                        $cls = $state.Classes[[string]$p.Owner]
                        return ($cls.StaticValues.ContainsKey([string]$p.Name) -and -not (Test-PhpTypedCellUninitialized $cls.StaticValues[[string]$p.Name] $cls.StaticValues ([string]$p.Name)))
                    }
                    $obj = $evalArgs[2]
                    if (-not (Is-PhpObject $obj)) { return $false }
                    if (-not (Test-PhpInstanceOf $obj.Class ([string]$p.Owner))) {
                        Throw-PhpError 'ReflectionException' ('Given object is not an instance of the class this property was declared in')
                    }
                    if ($p.PSObject.Properties['IsDynamic'] -and [bool]$p.IsDynamic) {
                        $rObj = Ensure-PhpPropertyTargetReady $obj $null ([string]$p.Name) 'read'
                        return $(if ($rObj.Props -is [System.Collections.Specialized.OrderedDictionary]) { $rObj.Props.Contains([string]$p.Name) } else { $rObj.Props.ContainsKey([string]$p.Name) })
                    }
                    if (Test-PhpPropertyIsVirtual $p) { return $false }
                    $rObj = Ensure-PhpPropertyTargetReady $obj $p ([string]$p.Name) 'read'
                    $st = Get-PhpObjectPropertyStorage $rObj $p ([string]$p.Name)
                    $rawPres = if ($st.Store -is [System.Collections.Specialized.OrderedDictionary]) { $st.Store.Contains($st.Key) } else { $st.Store.ContainsKey($st.Key) }
                    return ($rawPres -and -not (Test-PhpTypedCellUninitialized $st.Store[$st.Key] $st.Store $st.Key))
                }
                'ReflectionProperty::getValue' {
                    $p = $self.TargetProp
                    if ($p.Static) {
                        Ensure-PhpClassStaticsInitialized ([string]$p.Owner)
                        $cls = $state.Classes[[string]$p.Owner]
                        if (-not $cls.StaticValues.ContainsKey([string]$p.Name) -or (Test-PhpTypedCellUninitialized $cls.StaticValues[[string]$p.Name] $cls.StaticValues ([string]$p.Name))) {
                            Throw-PhpError 'Error' ('Typed static property ' + (Format-PhpClassDisplayName $p.Owner) + '::$' + $p.Name + ' must not be accessed before initialization')
                        }
                        $v = $cls.StaticValues[[string]$p.Name]
                        if (Is-PhpRefCell $v) { return $v.Value }
                        return $v
                    }
                    $obj = $evalArgs[2]
                    if (-not (Is-PhpObject $obj) -or -not (Test-PhpInstanceOf $obj.Class ([string]$p.Owner))) {
                        Throw-PhpError 'ReflectionException' ('Given object is not an instance of the class this property was declared in')
                    }
                    if ($p.PSObject.Properties['GetHook'] -and $null -ne $p.GetHook) {
                        return (Invoke-PhpPropertyHook $obj $p 'get')
                    }
                    if (Test-PhpPropertyIsVirtual $p) {
                        Throw-PhpError 'Error' ('Cannot read from set-only virtual property ' + (Format-PhpClassDisplayName $p.Owner) + '::$' + $p.Name)
                    }
                    $declArg = if ($p.PSObject.Properties['IsDynamic'] -and [bool]$p.IsDynamic) { $null } else { $p }
                    $rObj = Ensure-PhpPropertyTargetReady $obj $declArg ([string]$p.Name) 'read'
                    $st = Get-PhpObjectPropertyStorage $rObj $declArg ([string]$p.Name)
                    $rawPres = if ($st.Store -is [System.Collections.Specialized.OrderedDictionary]) { $st.Store.Contains($st.Key) } else { $st.Store.ContainsKey($st.Key) }
                    if (-not $rawPres -or (Test-PhpTypedCellUninitialized $st.Store[$st.Key] $st.Store $st.Key)) {
                        if (-not [string]::IsNullOrEmpty([string]$p.TypeName)) {
                            Throw-PhpError 'Error' ('Typed property ' + (Format-PhpClassDisplayName $p.Owner) + '::$' + $p.Name + ' must not be accessed before initialization')
                        }
                        return $null
                    }
                    $v = $st.Store[$st.Key]
                    if (Is-PhpRefCell $v) { return $v.Value }
                    return $v
                }
                'ReflectionProperty::setValue' {
                    $p = $self.TargetProp
                    if ($p.Static) {
                        Ensure-PhpClassStaticsInitialized ([string]$p.Owner)
                        $cls = $state.Classes[[string]$p.Owner]
                        $val = if ($evalArgs.Count -ge 4 -and $null -ne $evalArgs[3]) { $evalArgs[3] } else { $evalArgs[2] }
                        $val = Convert-PhpTypedValue $val ([string]$p.TypeName) ('property ' + $p.Name) $true (New-PhpPropertyTypedContext $p)
                        if ($cls.StaticValues.ContainsKey([string]$p.Name) -and (Is-PhpRefCell $cls.StaticValues[[string]$p.Name])) {
                            Set-PhpRefCellValue $cls.StaticValues[[string]$p.Name] $val $true
                        } else {
                            $cls.StaticValues[[string]$p.Name] = Copy-PhpValue $val
                        }
                        return $null
                    }
                    $obj = $evalArgs[2]
                    $val = $evalArgs[3]
                    if (-not (Is-PhpObject $obj) -or -not (Test-PhpInstanceOf $obj.Class ([string]$p.Owner))) {
                        Throw-PhpError 'ReflectionException' ('Given object is not an instance of the class this property was declared in')
                    }
                    if ($p.PSObject.Properties['SetHook'] -and $null -ne $p.SetHook) {
                        [void](Invoke-PhpPropertyHook $obj $p 'set' $val)
                        return $null
                    }
                    if (Test-PhpPropertyIsVirtual $p) {
                        Throw-PhpError 'Error' ('Cannot write to get-only virtual property ' + (Format-PhpClassDisplayName $p.Owner) + '::$' + $p.Name)
                    }
                    $declArg = if ($p.PSObject.Properties['IsDynamic'] -and [bool]$p.IsDynamic) { $null } else { $p }
                    $rObj = Ensure-PhpPropertyTargetReady $obj $declArg ([string]$p.Name) 'write'
                    $st = Get-PhpObjectPropertyStorage $rObj $declArg ([string]$p.Name)
                    $rawPres = if ($st.Store -is [System.Collections.Specialized.OrderedDictionary]) { $st.Store.Contains($st.Key) } else { $st.Store.ContainsKey($st.Key) }
                    $pres = ($rawPres -and -not (Test-PhpTypedCellUninitialized $st.Store[$st.Key] $st.Store $st.Key))
                    if ([bool]$p.Readonly -and $pres) {
                        Throw-PhpError 'Error' ('Cannot modify readonly property ' + (Format-PhpClassDisplayName $p.Owner) + '::$' + $p.Name)
                    }
                    $val = Convert-PhpTypedValue $val ([string]$p.TypeName) ('property ' + $p.Name) ([bool](Get-PhpDirectCallPolicy).ArgumentStrict) (New-PhpPropertyTypedContext $p)
                    if ($rawPres -and (Is-PhpRefCell $st.Store[$st.Key])) {
                        Set-PhpRefCellValue $st.Store[$st.Key] $val ([bool](Get-PhpDirectCallPolicy).ArgumentStrict)
                    } else {
                        $st.Store[$st.Key] = Copy-PhpValue $val
                    }
                    if ($rObj.PSObject.Properties['UnsetProps'] -and $null -ne $rObj.UnsetProps) {
                        $utk = if ($p.Visibility -eq 'private') { $p.Owner + '::' + $p.Name } else { [string]$p.Name }
                        [void]$rObj.UnsetProps.Remove($utk)
                    }
                    return $null
                }
                'ReflectionProperty::isLazy' {
                    $p = $self.TargetProp
                    $obj = $evalArgs[2]
                    if ($p.Static) { return $false }
                    if ($p.PSObject.Properties['IsDynamic'] -and [bool]$p.IsDynamic) { return $false }
                    if (-not (Test-PhpInstanceOf $obj.Class ([string]$p.Owner))) {
                        Throw-PhpError 'ReflectionException' ('Given object is not an instance of the class this property was declared in')
                    }
                    if (Test-PhpPropertyIsVirtual $p) { return $false }
                    $leaf = Resolve-PhpRealObject $obj
                    if (-not (Test-PhpIsUninitializedLazy $leaf)) { return $false }
                    $effDecl = if ($p.Visibility -eq 'private') { $p } else { Find-PhpProperty $leaf.Class ([string]$p.Name) $false }
                    if ($null -eq $effDecl -or (Test-PhpPropertyIsVirtual $effDecl)) { return $false }
                    $slotKey = Get-PhpLazySlotKeyForDeclared $leaf.Class $effDecl
                    return ($null -ne $leaf.LazyState.LazyProps -and $leaf.LazyState.LazyProps.Contains($slotKey))
                }
                'ReflectionProperty::getDocComment' {
                    $saveComments = if ($state.Ini.ContainsKey('opcache.save_comments')) { [string]$state.Ini['opcache.save_comments'] } else { '1' }
                    if ($saveComments -in @('0','false','off','no','')) { return $false }
                    $doc = if ($self.TargetProp.PSObject.Properties['DocComment']) { [string]$self.TargetProp.DocComment } else { '' }
                    if ([string]::IsNullOrEmpty($doc)) { return $false }
                    return (To-PhpBytes $doc)
                }
                'ReflectionReference::fromArrayElement' {
                    $rArr = $evalArgs[1]
                    $rKey = To-PhpKey $evalArgs[2]
                    if (-not (Is-PhpArray $rArr) -or -not $rArr.Items.Contains($rKey)) { return $null }
                    $el = $rArr.Items[$rKey]
                    if (-not (Is-PhpRefCell $el)) { return $null }
                    Ensure-PhpPrelude
                    $rrObj = [pscustomobject]@{
                        PhpType='object'; Id=(New-PhpObjectId); Class='ReflectionReference'
                        Props=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                        PrivateProps=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                    }
                    $rrId = [string][System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($el)
                    $rrObj.PrivateProps['ReflectionReference::id'] = To-PhpBytes $rrId
                    if (-not $state.ParsingInternalPrelude) { [void]$state.TrackedObjects.Add($rrObj) }
                    return $rrObj
                }
                'ReflectionProperty::skipLazyInitialization' {
                    $p = $self.TargetProp
                    $obj = $evalArgs[2]
                    if ($p.Static) {
                        Throw-PhpError 'ReflectionException' ('Can not use skipLazyInitialization on static property ' + (Format-PhpClassDisplayName $p.Owner) + '::$' + $p.Name)
                    }
                    if ($p.PSObject.Properties['IsDynamic'] -and [bool]$p.IsDynamic) {
                        Throw-PhpError 'ReflectionException' ('Can not use skipLazyInitialization on dynamic property ' + (Format-PhpClassDisplayName $p.Owner) + '::$' + $p.Name)
                    }
                    if (-not (Test-PhpInstanceOf $obj.Class ([string]$p.Owner))) {
                        Throw-PhpError 'ReflectionException' ('Given object is not an instance of the class this property was declared in')
                    }
                    $leaf = Resolve-PhpRealObject $obj
                    $effDecl = if ($p.Visibility -eq 'private') { $p } else { Find-PhpProperty $leaf.Class ([string]$p.Name) $false }
                    if ($null -eq $effDecl) { $effDecl = $p }
                    if (Test-PhpPropertyIsVirtual $effDecl) {
                        Throw-PhpError 'ReflectionException' ('Can not use skipLazyInitialization on virtual property ' + (Format-PhpClassDisplayName $effDecl.Owner) + '::$' + $effDecl.Name)
                    }
                    if ($leaf.Class -ne 'stdClass' -and $state.Classes.ContainsKey($leaf.Class) -and $state.Classes[$leaf.Class].PSObject.Properties['IsInternalPrelude'] -and [bool]$state.Classes[$leaf.Class].IsInternalPrelude) {
                        Throw-PhpError 'ReflectionException' ('Can not use skipLazyInitialization on property of internal class')
                    }
                    if (-not (Test-PhpIsUninitializedLazy $leaf)) { return $null }
                    $slotKey = Get-PhpLazySlotKeyForDeclared $leaf.Class $effDecl
                    if ($null -ne $leaf.LazyState.LazyProps -and $leaf.LazyState.LazyProps.Remove($slotKey)) {
                        $usePriv = ($slotKey.IndexOf('::') -gt 0)
                        Apply-PhpLazyDefaultToSlot $leaf ([pscustomobject]@{ SlotKey = $slotKey; UsePrivateStore = $usePriv; Declared = $effDecl })
                        Realize-PhpLazyObjectIfComplete $leaf
                    }
                    return $null
                }
                'ReflectionProperty::setRawValueWithoutLazyInitialization' {
                    $p = $self.TargetProp
                    $obj = $evalArgs[2]
                    $rawVal = $evalArgs[3]
                    if ($p.Static) {
                        Throw-PhpError 'ReflectionException' ('Can not use setRawValueWithoutLazyInitialization on static property ' + (Format-PhpClassDisplayName $p.Owner) + '::$' + $p.Name)
                    }
                    if ($p.PSObject.Properties['IsDynamic'] -and [bool]$p.IsDynamic) {
                        Throw-PhpError 'ReflectionException' ('Can not use setRawValueWithoutLazyInitialization on dynamic property ' + (Format-PhpClassDisplayName $p.Owner) + '::$' + $p.Name)
                    }
                    if (-not (Test-PhpInstanceOf $obj.Class ([string]$p.Owner))) {
                        Throw-PhpError 'ReflectionException' ('Given object is not an instance of the class this property was declared in')
                    }
                    $leaf = Resolve-PhpRealObject $obj
                    $effDecl = if ($p.Visibility -eq 'private') { $p } else { Find-PhpProperty $leaf.Class ([string]$p.Name) $false }
                    if ($null -eq $effDecl) { $effDecl = $p }
                    if (Test-PhpPropertyIsVirtual $effDecl) {
                        Throw-PhpError 'ReflectionException' ('Can not use setRawValueWithoutLazyInitialization on virtual property ' + (Format-PhpClassDisplayName $effDecl.Owner) + '::$' + $effDecl.Name)
                    }
                    if ($leaf.Class -ne 'stdClass' -and $state.Classes.ContainsKey($leaf.Class) -and $state.Classes[$leaf.Class].PSObject.Properties['IsInternalPrelude'] -and [bool]$state.Classes[$leaf.Class].IsInternalPrelude) {
                        Throw-PhpError 'ReflectionException' ('Can not use setRawValueWithoutLazyInitialization on property of internal class')
                    }
                    $slotKey = Get-PhpLazySlotKeyForDeclared $leaf.Class $effDecl
                    $isSlotCurrentlyLazy = ((Test-PhpIsUninitializedLazy $leaf) -and $null -ne $leaf.LazyState.LazyProps -and $leaf.LazyState.LazyProps.Contains($slotKey))
                    $st = Get-PhpObjectPropertyStorage $leaf $effDecl ([string]$effDecl.Name)
                    $rawPres = if ($st.Store -is [System.Collections.Specialized.OrderedDictionary]) { $st.Store.Contains($st.Key) } else { $st.Store.ContainsKey($st.Key) }
                    $pres = (-not $isSlotCurrentlyLazy -and $rawPres -and -not (Test-PhpTypedCellUninitialized $st.Store[$st.Key] $st.Store $st.Key))
                    if ([bool]$effDecl.Readonly -and $pres) {
                        Throw-PhpError 'Error' ('Cannot modify readonly property ' + (Format-PhpClassDisplayName $effDecl.Owner) + '::$' + $effDecl.Name)
                    }
                    $coerced = Convert-PhpTypedValue $rawVal ([string]$effDecl.TypeName) ('property ' + $effDecl.Name) ([bool](Get-PhpDirectCallPolicy).ArgumentStrict) (New-PhpPropertyTypedContext $effDecl)
                    $oldSlotVal = if ($rawPres) { $st.Store[$st.Key] } else { $null }
                    if ($rawPres -and (Is-PhpRefCell $oldSlotVal)) {
                        Set-PhpRefCellValue $oldSlotVal $coerced ([bool](Get-PhpDirectCallPolicy).ArgumentStrict)
                    } else {
                        $st.Store[$st.Key] = Copy-PhpValue $coerced
                    }
                    if ($leaf.PSObject.Properties['UnsetProps'] -and $null -ne $leaf.UnsetProps) {
                        $utk = if ($effDecl.Visibility -eq 'private') { $effDecl.Owner + '::' + $effDecl.Name } else { [string]$effDecl.Name }
                        [void]$leaf.UnsetProps.Remove($utk)
                    }
                    if ($isSlotCurrentlyLazy -and $null -ne $leaf.LazyState -and $null -ne $leaf.LazyState.LazyProps) {
                        [void]$leaf.LazyState.LazyProps.Remove($slotKey)
                        Realize-PhpLazyObjectIfComplete $leaf
                    }
                    if ($null -ne $oldSlotVal -and -not (Is-PhpRefCell $oldSlotVal)) {
                        Try-PhpDestructUnsetValue $oldSlotVal
                        if ($state.TrackedObjects.Count -gt 0) { Reclaim-PhpUnreachableObjects $obj $coerced $false $true }
                    }
                    return $null
                }
                'ReflectionProperty::__toString' {
                    return (To-PhpBytes ((Format-PhpReflectionPropertyLine $self.TargetProp) + "`n"))
                }
                'ReflectionProperty::getAttributes' {
                    $attrs = if ($self.TargetProp.PSObject.Properties['Attributes']) { $self.TargetProp.Attributes } else { @() }
                    $filter = if ($evalArgs.Count -ge 3) { $evalArgs[2] } else { $null }
                    $flags = if ($evalArgs.Count -ge 4) { [long]$evalArgs[3] } else { [long]0 }
                    $pScope = if ($self.TargetProp.PSObject.Properties['Owner']) { [string]$self.TargetProp.Owner } else { '' }
                    $pPropName = if ($self.TargetProp.PSObject.Properties['Name']) { [string]$self.TargetProp.Name } else { '' }
                    return (Build-PhpReflectionAttributes $attrs $filter $flags $pScope 'property' $pPropName '' 'ReflectionProperty')
                }
                'ReflectionParameter::__construct' {
                    $fnArg = $evalArgs[2]
                    $paramArg = $evalArgs[3]
                    $def = $null
                    $scopeClass = ''
                    if (Is-PhpArray $fnArg) {
                        $arrVals = @($fnArg.Items.Values)
                        if ($arrVals.Count -ne 2) { Throw-PhpError 'ReflectionException' 'Method does not exist' }
                        $clsTarget = $arrVals[0]
                        $mName = Get-PhpHostText $arrVals[1]
                        $clsName = if (Is-PhpObject $clsTarget) { [string]$clsTarget.Class } else { (Get-PhpHostText $clsTarget).TrimStart('\') }
                        if ($phpPreludeTriggers.Contains($clsName)) { Ensure-PhpPrelude }
                        if ($clsName -ine 'stdClass' -and -not $state.Classes.ContainsKey($clsName) -and -not $state.Interfaces.ContainsKey($clsName) -and -not $state.Traits.ContainsKey($clsName)) {
                            [void](Invoke-PhpAutoload $clsName)
                        }
                        $def = if ($state.Interfaces.ContainsKey($clsName) -and $state.Interfaces[$clsName].Methods.ContainsKey($mName)) { $state.Interfaces[$clsName].Methods[$mName] } elseif ($state.Traits.ContainsKey($clsName)) { $null } else { Find-OptionalPhpMethod $clsName $mName }
                        if ($null -eq $def -and $state.Traits.ContainsKey($clsName)) {
                            foreach ($tm in @($state.Traits[$clsName].Methods)) { if (Test-PhpNameEqual ([string]$tm.Name) $mName) { $def = $tm; break } }
                        }
                        if ($null -eq $def) { Throw-PhpError 'ReflectionException' ('Method ' + $clsName + '::' + $mName + '() does not exist') }
                        $scopeClass = if ($def.PSObject.Properties['Owner'] -and -not [string]::IsNullOrEmpty([string]$def.Owner)) { [string]$def.Owner } else { $clsName }
                    } elseif ($null -ne $fnArg -and $fnArg.PSObject.Properties['PhpType'] -and $fnArg.PhpType -ceq 'closure') {
                        $def = $fnArg.Definition
                        $scopeClass = if ($fnArg.PSObject.Properties['ClassContext'] -and $null -ne $fnArg.ClassContext) { [string]$fnArg.ClassContext } else { '' }
                    } elseif ($null -ne $fnArg -and $fnArg.PSObject.Properties['PhpType'] -and $fnArg.PhpType -ceq 'first_class_callable') {
                        $def = Get-PhpFccSignatureDef $fnArg
                        if ($null -eq $def) { $def = [pscustomobject]@{ Kind='functiondef'; Name=[string]$fnArg.Name; Params=@() } }
                        $scopeClass = if ($fnArg.PSObject.Properties['ScopeClass']) { [string]$fnArg.ScopeClass } else { '' }
                    } elseif (Is-PhpStringValue $fnArg) {
                        $fnTxt = (Get-PhpHostText $fnArg).TrimStart('\')
                        $splitIdx = $fnTxt.IndexOf('::')
                        if ($splitIdx -gt 0) {
                            $clsName = $fnTxt.Substring(0, $splitIdx)
                            $mName = $fnTxt.Substring($splitIdx + 2)
                            if ($phpPreludeTriggers.Contains($clsName)) { Ensure-PhpPrelude }
                            $def = Find-OptionalPhpMethod $clsName $mName
                            if ($null -eq $def) { Throw-PhpError 'ReflectionException' ('Method ' + $clsName + '::' + $mName + '() does not exist') }
                            $scopeClass = [string]$def.Owner
                        } else {
                            if ($state.Functions.ContainsKey($fnTxt)) { $def = $state.Functions[$fnTxt] }
                            elseif ($phpBuiltinNames.Contains($fnTxt) -or (Test-PhpNativeFunction $fnTxt)) { $def = Get-PhpBuiltinSignatureDef $fnTxt }
                            if ($null -eq $def) { Throw-PhpError 'ReflectionException' ('Function ' + $fnTxt + '() does not exist') }
                        }
                    } else {
                        Throw-PhpError 'TypeError' 'ReflectionParameter::__construct(): Argument #1 ($function) must be a callable'
                    }
                    $ps = @($def.Params)
                    $foundParam = $null
                    $foundPos = [long]0
                    if ($paramArg -is [long] -or $paramArg -is [int]) {
                        $idx = [int]$paramArg
                        if ($idx -ge 0 -and $idx -lt $ps.Count) { $foundParam = $ps[$idx]; $foundPos = [long]$idx }
                    } elseif (Is-PhpStringValue $paramArg) {
                        $pName = Get-PhpHostText $paramArg
                        for ($pi = 0; $pi -lt $ps.Count; $pi++) {
                            if (Test-PhpRawNameEqual ([string]$ps[$pi].Name) $pName) { $foundParam = $ps[$pi]; $foundPos = [long]$pi; break }
                        }
                    }
                    if ($null -eq $foundParam) {
                        Throw-PhpError 'ReflectionException' 'Parameter does not exist'
                    }
                    $self.Props['name'] = To-PhpBytes ([string]$foundParam.Name)
                    $self | Add-Member -NotePropertyName ParamDef -NotePropertyValue $foundParam -Force
                    $self | Add-Member -NotePropertyName Position -NotePropertyValue $foundPos -Force
                    $self | Add-Member -NotePropertyName ScopeClass -NotePropertyValue $scopeClass -Force
                    return $null
                }
                'ReflectionParameter::getName' { return (To-PhpBytes ([string]$self.ParamDef.Name)) }
                'ReflectionParameter::getPosition' { return [long]$self.Position }
                'ReflectionParameter::hasType' { return (-not [string]::IsNullOrEmpty([string]$self.ParamDef.TypeName)) }
                'ReflectionParameter::getType' { return (New-PhpReflectionNamedType ([string]$self.ParamDef.TypeName)) }
                'ReflectionParameter::allowsNull' { return (Test-PhpParameterTypeAllowsNull ([string]$self.ParamDef.TypeName)) }
                'ReflectionParameter::isOptional' { return ($null -ne $self.ParamDef.Default -or [bool]$self.ParamDef.Variadic) }
                'ReflectionParameter::isDefaultValueAvailable' { return ($null -ne $self.ParamDef.Default) }
                'ReflectionParameter::getDefaultValue' {
                    if ($null -eq $self.ParamDef.Default) { Throw-PhpError 'ReflectionException' 'Internal error: Failed to retrieve the default value' }
                    return (Invoke-PhpExpr $self.ParamDef.Default)
                }
                'ReflectionParameter::isPassedByReference' { return [bool]$self.ParamDef.ByRef }
                'ReflectionParameter::isVariadic' { return [bool]$self.ParamDef.Variadic }
                'ReflectionParameter::isPromoted' { return [bool]$self.ParamDef.Promoted }
                'ReflectionParameter::isCallable' {
                    Write-PhpDiagnostic 8192 'Method ReflectionParameter::isCallable() is deprecated since 8.0, use ReflectionParameter::getType() instead'
                    $rawT = ([string]$self.ParamDef.TypeName).TrimStart('?')
                    if ([string]::IsNullOrEmpty($rawT)) { return $false }
                    foreach ($pt in @($rawT.Split([char]'|') | ForEach-Object { $_.Trim().TrimStart('\').ToLowerInvariant() })) {
                        if ($pt -ceq 'callable') { return $true }
                    }
                    return $false
                }
                'ReflectionParameter::getClass' {
                    Write-PhpDiagnostic 8192 'Method ReflectionParameter::getClass() is deprecated since 8.0, use ReflectionParameter::getType() instead'
                    $rawT = ([string]$self.ParamDef.TypeName).TrimStart('?')
                    if ([string]::IsNullOrEmpty($rawT)) { return $null }
                    $builtinTypes = @('int','float','string','bool','array','object','callable','iterable','mixed','void','never','null','true','false','static')
                    $partsT = @($rawT.Split([char]'|') | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' })
                    $clsCand = $null
                    foreach ($pt in $partsT) {
                        if ($pt.Contains('&')) { return $null }
                        if ($pt.ToLowerInvariant() -notin $builtinTypes) {
                            if ($null -ne $clsCand) { return $null }
                            $clsCand = $pt
                        }
                    }
                    if ($null -eq $clsCand) { return $null }
                    $pLow = $clsCand.ToLowerInvariant()
                    $resolvedCls = $clsCand.TrimStart('\')
                    if ($pLow -ceq 'self' -and $self.PSObject.Properties['ScopeClass'] -and -not [string]::IsNullOrEmpty([string]$self.ScopeClass)) {
                        $resolvedCls = [string]$self.ScopeClass
                    } elseif ($pLow -ceq 'parent' -and $self.PSObject.Properties['ScopeClass'] -and $state.Classes.ContainsKey([string]$self.ScopeClass)) {
                        $pOwner = $state.Classes[[string]$self.ScopeClass].Parent
                        if (-not [string]::IsNullOrEmpty([string]$pOwner)) { $resolvedCls = [string]$pOwner }
                    }
                    return (Invoke-PhpExpr ([pscustomobject]@{ Kind='new'; Name='ReflectionClass'; Args=@([pscustomobject]@{ Kind='literal'; Value=(To-PhpBytes $resolvedCls) }) }))
                }
                'ReflectionParameter::getAttributes' {
                    $attrs = if ($self.ParamDef.PSObject.Properties['Attributes']) { $self.ParamDef.Attributes } else { @() }
                    $filter = if ($evalArgs.Count -ge 3) { $evalArgs[2] } else { $null }
                    $flags = if ($evalArgs.Count -ge 4) { [long]$evalArgs[3] } else { [long]0 }
                    $paramScope = if ($self.PSObject.Properties['ScopeClass']) { [string]$self.ScopeClass } else { '' }
                    $paramPropName = if ($self.PSObject.Properties['PropertyName']) { [string]$self.PropertyName } else { '' }
                    return (Build-PhpReflectionAttributes $attrs $filter $flags $paramScope 'parameter' $paramPropName '' 'ReflectionParameter')
                }
                'ReflectionParameter::__toString' {
                    return (To-PhpBytes (Format-PhpReflectionParameterLine $self.ParamDef ([int]$self.Position)))
                }
                'ReflectionClassConstant::__construct' {
                    $first = $evalArgs[2]
                    $kName = Get-PhpHostText $evalArgs[3]
                    $className = if (Is-PhpObject $first) { [string]$first.Class } else { (Get-PhpHostText $first).TrimStart('\') }
                    if ($phpPreludeTriggers.Contains($className)) { Ensure-PhpPrelude }
                    if (-not $state.Classes.ContainsKey($className) -and -not $state.Interfaces.ContainsKey($className) -and -not $state.Traits.ContainsKey($className)) {
                        [void](Invoke-PhpAutoload $className)
                    }
                    if (-not $state.Classes.ContainsKey($className) -and -not $state.Interfaces.ContainsKey($className) -and -not $state.Traits.ContainsKey($className)) {
                        Throw-PhpError 'ReflectionException' ('Class "' + $className + '" does not exist')
                    }
                    $entry = $null
                    if ($state.Classes.ContainsKey($className)) {
                        foreach ($cls in (Get-PhpClassChain $className)) {
                            if ($cls.Constants.ContainsKey($kName)) {
                                $cand = $cls.Constants[$kName]
                                if ($cand.Visibility -ceq 'private' -and -not (Test-PhpNameEqual $cls.Name $className)) { continue }
                                $entry = $cand; break
                            }
                        }
                        if ($null -eq $entry) {
                            foreach ($cls in (Get-PhpClassChain $className)) {
                                foreach ($ifaceName in $cls.Interfaces) {
                                    foreach ($iface in (Get-PhpInterfaceChain $ifaceName)) {
                                        if ($iface.Constants.ContainsKey($kName)) { $entry = $iface.Constants[$kName]; break }
                                    }
                                    if ($null -ne $entry) { break }
                                }
                                if ($null -ne $entry) { break }
                            }
                        }
                    } elseif ($state.Interfaces.ContainsKey($className)) {
                        foreach ($iface in (Get-PhpInterfaceChain $className)) {
                            if ($iface.Constants.ContainsKey($kName)) { $entry = $iface.Constants[$kName]; break }
                        }
                    } elseif ($state.Traits.ContainsKey($className)) {
                        $trDefC = $state.Traits[$className]
                        if ($trDefC.PSObject.Properties['ConstantEntries'] -and $trDefC.ConstantEntries.ContainsKey($kName)) {
                            $entry = $trDefC.ConstantEntries[$kName]
                        }
                    }
                    if ($null -eq $entry) {
                        Throw-PhpError 'ReflectionException' ('Constant ' + $className + '::' + $kName + ' does not exist')
                    }
                    $ownerCls = if ($entry.PSObject.Properties['Owner']) { [string]$entry.Owner } else { $className }
                    $self.Props['name'] = To-PhpBytes $kName
                    $self.Props['class'] = To-PhpBytes $ownerCls
                    $self | Add-Member -NotePropertyName TargetConst -NotePropertyValue $entry -Force
                    $self | Add-Member -NotePropertyName ConstName -NotePropertyValue $kName -Force
                    return $null
                }
                'ReflectionClassConstant::getValue' { return (Evaluate-PhpLazyConstantEntry $self.TargetConst ([string]$self.ConstName)) }
                'ReflectionClassConstant::isPublic' { return ([string]$self.TargetConst.Visibility -ceq 'public') }
                'ReflectionClassConstant::isProtected' { return ([string]$self.TargetConst.Visibility -ceq 'protected') }
                'ReflectionClassConstant::isPrivate' { return ([string]$self.TargetConst.Visibility -ceq 'private') }
                'ReflectionClassConstant::isFinal' { return ($self.TargetConst.PSObject.Properties['Final'] -and [bool]$self.TargetConst.Final) }
                'ReflectionClassConstant::getDocComment' {
                    $saveComments = if ($state.Ini.ContainsKey('opcache.save_comments')) { [string]$state.Ini['opcache.save_comments'] } else { '1' }
                    if ($saveComments -in @('0','false','off','no','')) { return $false }
                    $doc = if ($self.TargetConst.PSObject.Properties['DocComment']) { [string]$self.TargetConst.DocComment } else { '' }
                    if ([string]::IsNullOrEmpty($doc)) { return $false }
                    return (To-PhpBytes $doc)
                }
                'ReflectionClassConstant::getDeclaringClass' {
                    $ownerCls = if ($self.TargetConst.PSObject.Properties['Owner']) { [string]$self.TargetConst.Owner } else { Get-PhpHostText $self.Props['class'] }
                    return (Invoke-PhpExpr ([pscustomobject]@{
                        Kind='new'; Name='ReflectionClass'
                        Args=@([pscustomobject]@{Kind='literal'; Value=(To-PhpBytes $ownerCls)})
                    }))
                }
                'ReflectionClassConstant::getAttributes' {
                    $attrs = if ($self.TargetConst.PSObject.Properties['Attributes']) { $self.TargetConst.Attributes } else { @() }
                    $filter = if ($evalArgs.Count -ge 3) { $evalArgs[2] } else { $null }
                    $flags = if ($evalArgs.Count -ge 4) { [long]$evalArgs[3] } else { [long]0 }
                    $cScope = if ($self.TargetConst.PSObject.Properties['Owner']) { [string]$self.TargetConst.Owner } else { Get-PhpHostText $self.Props['class'] }
                    return (Build-PhpReflectionAttributes $attrs $filter $flags $cScope 'class_constant' '' '' 'ReflectionClassConstant')
                }
                'ReflectionClassConstant::__toString' {
                    return (To-PhpBytes ((Format-PhpReflectionConstantLine $self.TargetConst ([string]$self.ConstName)) + "`n"))
                }
                'ReflectionConstant::__construct' {
                    $cName = (Get-PhpHostText $evalArgs[2]).TrimStart('\')
                    $found = $false; $cVal = $null
                    if ($state.Constants.ContainsKey($cName)) { $found = $true; $cVal = $state.Constants[$cName] }
                    elseif ($phpConstants.ContainsKey($cName)) { $found = $true; $cVal = $phpConstants[$cName] }
                    if (-not $found) {
                        Throw-PhpError 'ReflectionException' ('Constant ' + $cName + ' does not exist')
                    }
                    $self.Props['name'] = To-PhpBytes $cName
                    $self | Add-Member -NotePropertyName ConstName -NotePropertyValue $cName -Force
                    $self | Add-Member -NotePropertyName ConstValue -NotePropertyValue (ConvertTo-PhpOwnedValue $cVal) -Force
                    return $null
                }
                'ReflectionConstant::getValue' { return (Copy-PhpValue $self.ConstValue) }
                'ReflectionConstant::isDeprecated' { return $false }
                'ReflectionConstant::getNamespaceName' {
                    $cn = [string]$self.ConstName
                    $idx = $cn.LastIndexOf('\')
                    if ($idx -lt 0) { return (To-PhpBytes '') }
                    return (To-PhpBytes ($cn.Substring(0, $idx)))
                }
                'ReflectionConstant::getShortName' {
                    $cn = [string]$self.ConstName
                    $idx = $cn.LastIndexOf('\')
                    if ($idx -lt 0) { return (To-PhpBytes $cn) }
                    return (To-PhpBytes ($cn.Substring($idx + 1)))
                }
                'ReflectionConstant::inNamespace' { return ([string]$self.ConstName).Contains('\') }
                'ReflectionConstant::getAttributes' {
                    $attrs = if ($state.ConstantAttributes.ContainsKey($self.ConstName)) { $state.ConstantAttributes[$self.ConstName] } else { @() }
                    $filter = if ($evalArgs.Count -ge 3) { $evalArgs[2] } else { $null }
                    $flags = if ($evalArgs.Count -ge 4) { [long]$evalArgs[3] } else { [long]0 }
                    return (Build-PhpReflectionAttributes $attrs $filter $flags '' 'constant' '' '' 'ReflectionConstant')
                }
                'ReflectionConstant::isDeprecated' {
                    $attrs = if ($state.ConstantAttributes.ContainsKey($self.ConstName)) { $state.ConstantAttributes[$self.ConstName] } else { @() }
                    return [bool](Test-PhpHasAttrName $attrs 'Deprecated')
                }
                'ReflectionConstant::__toString' {
                    $valType = Get-PhpBuiltinTypeName $self.ConstValue
                    return (To-PhpBytes ('Constant [ ' + $valType + ' ' + $self.ConstName + " ] { " + (To-PhpText $self.ConstValue) + " }`n"))
                }
                'ReflectionEnum::__construct' {
                    $target = $evalArgs[2]
                    $className = if (Is-PhpObject $target) { [string]$target.Class } elseif (Is-PhpStringValue $target) { (Get-PhpHostText $target).TrimStart('\') } else { Throw-PhpError 'TypeError' 'ReflectionEnum::__construct(): Argument #1 ($objectOrClass) must be of type object|string' }
                    if ($phpPreludeTriggers.Contains($className)) { Ensure-PhpPrelude }
                    if ($className -ine 'stdClass' -and -not $state.Classes.ContainsKey($className) -and -not $state.Interfaces.ContainsKey($className) -and -not $state.Traits.ContainsKey($className)) {
                        [void](Invoke-PhpAutoload $className)
                    }
                    if (-not $state.Classes.ContainsKey($className)) {
                        Throw-PhpError 'ReflectionException' ('Class "' + $className + '" does not exist')
                    }
                    $resolved = [string]$state.Classes[$className].Name
                    if (-not ($state.Classes[$resolved].PSObject.Properties['Enum'] -and [bool]$state.Classes[$resolved].Enum)) {
                        Throw-PhpError 'ReflectionException' ('Class "' + $resolved + '" is not an enum')
                    }
                    $self.Props['name'] = To-PhpBytes $resolved
                    $self | Add-Member -NotePropertyName TargetClass -NotePropertyValue $resolved -Force
                    return $null
                }
                'ReflectionEnum::hasCase' {
                    $c = [string]$self.TargetClass
                    $cName = Get-PhpHostText $evalArgs[2]
                    $cls = $state.Classes[$c]
                    return [bool]($cls.Constants.ContainsKey($cName) -and $cls.Constants[$cName].PSObject.Properties['IsEnumCase'] -and [bool]$cls.Constants[$cName].IsEnumCase)
                }
                'ReflectionEnum::getCase' {
                    $c = [string]$self.TargetClass
                    $cName = Get-PhpHostText $evalArgs[2]
                    $cls = $state.Classes[$c]
                    $caseCls = if ($null -ne $cls.BackingType) { 'ReflectionEnumBackedCase' } else { 'ReflectionEnumUnitCase' }
                    return (Invoke-PhpExpr ([pscustomobject]@{
                        Kind='new'; Name=$caseCls
                        Args=@([pscustomobject]@{Kind='literal'; Value=(To-PhpBytes $c)}, [pscustomobject]@{Kind='literal'; Value=(To-PhpBytes $cName)})
                    }))
                }
                'ReflectionEnum::getCases' {
                    $c = [string]$self.TargetClass
                    $cls = $state.Classes[$c]
                    $caseCls = if ($null -ne $cls.BackingType) { 'ReflectionEnumBackedCase' } else { 'ReflectionEnumUnitCase' }
                    $out = New-PhpArray
                    foreach ($ec in @($cls.EnumCases)) {
                        $rc = Invoke-PhpExpr ([pscustomobject]@{
                            Kind='new'; Name=$caseCls
                            Args=@([pscustomobject]@{Kind='literal'; Value=(To-PhpBytes $c)}, [pscustomobject]@{Kind='literal'; Value=(To-PhpBytes ([string]$ec.EnumCase))})
                        })
                        Set-PhpArrayItem $out $null $rc $true
                    }
                    return $out
                }
                'ReflectionEnum::isBacked' {
                    $c = [string]$self.TargetClass
                    return ($null -ne $state.Classes[$c].BackingType)
                }
                'ReflectionEnum::getBackingType' {
                    $c = [string]$self.TargetClass
                    $bt = $state.Classes[$c].BackingType
                    if ([string]::IsNullOrEmpty([string]$bt)) { return $null }
                    return (New-PhpReflectionNamedType ([string]$bt))
                }
                'ReflectionEnumUnitCase::__construct' {
                    $first = $evalArgs[2]
                    $cName = Get-PhpHostText $evalArgs[3]
                    $className = if (Is-PhpObject $first) { [string]$first.Class } elseif (Is-PhpStringValue $first) { (Get-PhpHostText $first).TrimStart('\') } else { '' }
                    if ($phpPreludeTriggers.Contains($className)) { Ensure-PhpPrelude }
                    if (-not $state.Classes.ContainsKey($className)) { [void](Invoke-PhpAutoload $className) }
                    if (-not $state.Classes.ContainsKey($className) -or -not ($state.Classes[$className].PSObject.Properties['Enum'] -and [bool]$state.Classes[$className].Enum)) {
                        Throw-PhpError 'ReflectionException' ('Class "' + $className + '" is not an enum')
                    }
                    $resolved = [string]$state.Classes[$className].Name
                    $cls = $state.Classes[$resolved]
                    if (-not $cls.Constants.ContainsKey($cName) -or -not ($cls.Constants[$cName].PSObject.Properties['IsEnumCase'] -and [bool]$cls.Constants[$cName].IsEnumCase)) {
                        Throw-PhpError 'ReflectionException' ('Case ' + $resolved + '::' + $cName + ' does not exist')
                    }
                    $entry = $cls.Constants[$cName]
                    $self.Props['name'] = To-PhpBytes $cName
                    $self.Props['class'] = To-PhpBytes $resolved
                    $self | Add-Member -NotePropertyName TargetConst -NotePropertyValue $entry -Force
                    $self | Add-Member -NotePropertyName ConstName -NotePropertyValue $cName -Force
                    $self | Add-Member -NotePropertyName EnumClassName -NotePropertyValue $resolved -Force
                    return $null
                }
                'ReflectionEnumUnitCase::getEnum' {
                    return (Invoke-PhpExpr ([pscustomobject]@{
                        Kind='new'; Name='ReflectionEnum'
                        Args=@([pscustomobject]@{Kind='literal'; Value=(To-PhpBytes ([string]$self.EnumClassName))})
                    }))
                }
                'ReflectionEnumBackedCase::getBackingValue' {
                    $cls = $state.Classes[[string]$self.EnumClassName]
                    Ensure-PhpEnumCasesInitialized $cls
                    $cVal = Evaluate-PhpLazyConstantEntry $self.TargetConst ([string]$self.ConstName)
                    return $cVal.Props['value']
                }
                'SplObjectStorage::attach' {
                    if (-not $self.PSObject.Properties['StorageEntries']) {
                        $self | Add-Member -NotePropertyName StorageEntries -NotePropertyValue ([System.Collections.Generic.List[object]]::new()) -Force
                        $self | Add-Member -NotePropertyName StorageCursor -NotePropertyValue ([int]0) -Force
                    }
                    $obj = $evalArgs[2]
                    if (-not (Is-PhpObject $obj)) {
                        Throw-PhpError 'TypeError' ('SplObjectStorage::attach(): Argument #1 ($object) must be of type object, ' + (Get-PhpBuiltinTypeName $obj) + ' given')
                    }
                    $info = if ($evalArgs.Count -ge 4) { $evalArgs[3] } else { $null }
                    foreach ($e in $self.StorageEntries) {
                        if ([object]::ReferenceEquals($e.Obj, $obj)) { $e.Info = $info; return $null }
                    }
                    [void]$self.StorageEntries.Add([pscustomobject]@{ Obj=$obj; Info=$info })
                    return $null
                }
                'SplObjectStorage::detach' {
                    if (-not $self.PSObject.Properties['StorageEntries']) { return $null }
                    $obj = $evalArgs[2]
                    if (-not (Is-PhpObject $obj)) {
                        Throw-PhpError 'TypeError' ('SplObjectStorage::detach(): Argument #1 ($object) must be of type object, ' + (Get-PhpBuiltinTypeName $obj) + ' given')
                    }
                    for ($si = 0; $si -lt $self.StorageEntries.Count; $si++) {
                        if ([object]::ReferenceEquals($self.StorageEntries[$si].Obj, $obj)) {
                            $self.StorageEntries.RemoveAt($si)
                            if ($self.StorageCursor -gt $si) { $self.StorageCursor-- }
                            break
                        }
                    }
                    return $null
                }
                'SplObjectStorage::contains' {
                    if (-not $self.PSObject.Properties['StorageEntries']) { return $false }
                    $obj = $evalArgs[2]
                    if (-not (Is-PhpObject $obj)) {
                        Throw-PhpError 'TypeError' ('SplObjectStorage::contains(): Argument #1 ($object) must be of type object, ' + (Get-PhpBuiltinTypeName $obj) + ' given')
                    }
                    foreach ($e in $self.StorageEntries) {
                        if ([object]::ReferenceEquals($e.Obj, $obj)) { return $true }
                    }
                    return $false
                }
                'SplObjectStorage::count' {
                    if (-not $self.PSObject.Properties['StorageEntries']) { return [long]0 }
                    return [long]$self.StorageEntries.Count
                }
                'SplObjectStorage::rewind' { $self | Add-Member -NotePropertyName StorageCursor -NotePropertyValue ([int]0) -Force; return $null }
                'SplObjectStorage::valid' {
                    if (-not $self.PSObject.Properties['StorageEntries']) { return $false }
                    $cur = if ($self.PSObject.Properties['StorageCursor']) { [int]$self.StorageCursor } else { 0 }
                    return ($cur -ge 0 -and $cur -lt $self.StorageEntries.Count)
                }
                'SplObjectStorage::current' { return $self.StorageEntries[[int]$self.StorageCursor].Obj }
                'SplObjectStorage::key' { return [long]$self.StorageCursor }
                'SplObjectStorage::next' { $self.StorageCursor++; return $null }
                'SplObjectStorage::getInfo' { return $self.StorageEntries[[int]$self.StorageCursor].Info }
                'SplObjectStorage::setInfo' { $self.StorageEntries[[int]$self.StorageCursor].Info = $evalArgs[2]; return $null }
                'SplObjectStorage::offsetGet' {
                    if ($self.PSObject.Properties['StorageEntries']) {
                        $obj = $evalArgs[2]
                        if (Is-PhpObject $obj) {
                            foreach ($e in $self.StorageEntries) {
                                if ([object]::ReferenceEquals($e.Obj, $obj)) { return $e.Info }
                            }
                        }
                    }
                    Throw-PhpError 'UnexpectedValueException' 'Object not found in storage'
                }
                'SplObjectStorage::__serialize' {
                    $outer = New-PhpArray
                    $items = New-PhpArray
                    if ($self.PSObject.Properties['StorageEntries']) {
                        foreach ($e in $self.StorageEntries) {
                            Set-PhpArrayItem $items $null $e.Obj $true
                            Set-PhpArrayItem $items $null $e.Info $true
                        }
                    }
                    $propsArr = New-PhpArray
                    Set-PhpArrayItem $outer $null $items $true
                    Set-PhpArrayItem $outer $null $propsArr $true
                    return $outer
                }
                'SplObjectStorage::__unserialize' {
                    $list = [System.Collections.Generic.List[object]]::new()
                    $data = $evalArgs[2]
                    if (Is-PhpArray $data) {
                        $pairArr = Get-PhpArrayItem $data ([long]0)
                        if (Is-PhpArray $pairArr) {
                            $vals = @($pairArr.Items.Values)
                            for ($ui = 0; $ui + 1 -lt $vals.Count; $ui += 2) {
                                $uObj = $vals[$ui]; if (Is-PhpRefCell $uObj) { $uObj = $uObj.Value }
                                $uInf = $vals[$ui + 1]; if (Is-PhpRefCell $uInf) { $uInf = $uInf.Value }
                                [void]$list.Add([pscustomobject]@{ Obj=$uObj; Info=$uInf })
                            }
                        }
                    }
                    $self | Add-Member -NotePropertyName StorageEntries -NotePropertyValue $list -Force
                    $self | Add-Member -NotePropertyName StorageCursor -NotePropertyValue ([int]0) -Force
                    return $null
                }
                'ArrayIterator::__construct' {
                    $src = if ($evalArgs.Count -ge 3) { $evalArgs[2] } else { New-PhpArray }
                    if (Is-PhpObject $src) {
                        Write-PhpDiagnostic 8192 'ArrayIterator::__construct(): Using an object as a backing array for ArrayIterator is deprecated, as it allows violating class constraints and invariants'
                        $self | Add-Member -NotePropertyName BackingObject -NotePropertyValue $src -Force
                    } else {
                        $self | Add-Member -NotePropertyName BackingObject -NotePropertyValue $null -Force
                    }
                    $arr = ConvertTo-PhpContainerArray $src 'ArrayIterator::__construct'
                    $self | Add-Member -NotePropertyName ArrayData -NotePropertyValue $arr -Force
                    $self | Add-Member -NotePropertyName ArrayKeys -NotePropertyValue @($arr.Items.Keys) -Force
                    $self | Add-Member -NotePropertyName ArrayCursor -NotePropertyValue ([int]0) -Force
                    $self | Add-Member -NotePropertyName AoFlags -NotePropertyValue $(if ($evalArgs.Count -ge 4) { [long]$evalArgs[3] } else { [long]0 }) -Force
                    return $null
                }
                'ArrayContainer::getFlags' {
                    if ($self.PSObject.Properties['AoFlags']) { return [long]$self.AoFlags }
                    return [long]0
                }
                'IteratorIterator::__construct' {
                    $srcIter = $evalArgs[2]
                    $resolvedIter = $null
                    if ($evalArgs.Count -ge 4 -and $null -ne $evalArgs[3]) {
                        $clsHint = (Get-PhpHostText $evalArgs[3]).TrimStart('\')
                        $clsRes = Resolve-PhpClass $clsHint
                        if (-not [string]::IsNullOrEmpty($clsRes)) {
                            $mGi = Find-OptionalPhpMethod $clsRes 'getIterator'
                            if ($null -ne $mGi) {
                                $resolvedIter = Invoke-PhpCallable $mGi @() $srcIter $mGi.Owner
                            }
                        }
                    }
                    if ($null -eq $resolvedIter) {
                        $resolvedIter = Resolve-PhpAggregateIterator $srcIter
                    }
                    $self | Add-Member -NotePropertyName InnerIterator -NotePropertyValue $resolvedIter -Force
                    return $null
                }
                'IteratorIterator::getInnerIterator' {
                    if ($self.PSObject.Properties['InnerIterator']) { return $self.InnerIterator }
                    return $null
                }
                'IteratorIterator::rewind' {
                    [void](Invoke-PhpMethod $self.InnerIterator 'rewind' @())
                    return $null
                }
                'IteratorIterator::valid' {
                    return (Is-Truthy (Invoke-PhpMethod $self.InnerIterator 'valid' @()))
                }
                'IteratorIterator::current' {
                    return (Invoke-PhpMethod $self.InnerIterator 'current' @())
                }
                'IteratorIterator::key' {
                    return (Invoke-PhpMethod $self.InnerIterator 'key' @())
                }
                'IteratorIterator::next' {
                    [void](Invoke-PhpMethod $self.InnerIterator 'next' @())
                    return $null
                }
                'CallbackFilterIterator::__construct' {
                    $self | Add-Member -NotePropertyName FilterCallback -NotePropertyValue $evalArgs[2] -Force
                    return $null
                }
                'CallbackFilterIterator::accept' {
                    $curV = Invoke-PhpMethod $self 'current' @()
                    $curK = Invoke-PhpMethod $self 'key' @()
                    $res = Invoke-PhpValueCallable $self.FilterCallback @($curV, $curK, $self.InnerIterator) 'CallbackFilterIterator::accept'
                    return (Is-Truthy $res)
                }
                'RegexIterator::__construct' {
                    $self | Add-Member -NotePropertyName RegexPattern -NotePropertyValue (To-PhpText $evalArgs[2]) -Force
                    $self | Add-Member -NotePropertyName RegexMode -NotePropertyValue $(if ($evalArgs.Count -ge 4) { [long]$evalArgs[3] } else { [long]0 }) -Force
                    $self | Add-Member -NotePropertyName RegexFlags -NotePropertyValue $(if ($evalArgs.Count -ge 5) { [long]$evalArgs[4] } else { [long]0 }) -Force
                    $self | Add-Member -NotePropertyName RegexPregFlags -NotePropertyValue $(if ($evalArgs.Count -ge 6) { [long]$evalArgs[5] } else { [long]0 }) -Force
                    return $null
                }
                'RegexIterator::accept' {
                    $flags = if ($self.PSObject.Properties['RegexFlags']) { [long]$self.RegexFlags } else { [long]0 }
                    $subj = if (($flags -band 1) -ne 0) { Invoke-PhpMethod $self 'key' @() } else { Invoke-PhpMethod $self 'current' @() }
                    if (Is-PhpArray $subj) { return (($flags -band 2) -ne 0) }
                    $mCnt = Invoke-PhpFunction 'preg_match' @((To-PhpBytes ([string]$self.RegexPattern)), (To-PhpBytes $subj))
                    $matched = ([long]$mCnt -gt 0)
                    if (($flags -band 2) -ne 0) { return (-not $matched) }
                    return $matched
                }
                'RecursiveIteratorIterator::__construct' {
                    $rootIter = Resolve-PhpAggregateIterator $evalArgs[2]
                    $mode = if ($evalArgs.Count -ge 4) { [long]$evalArgs[3] } else { [long]0 }
                    $rFlags = if ($evalArgs.Count -ge 5) { [long]$evalArgs[4] } else { [long]0 }
                    $self | Add-Member -NotePropertyName RecIterRoot -NotePropertyValue $rootIter -Force
                    $self | Add-Member -NotePropertyName RecIterMode -NotePropertyValue $mode -Force
                    $self | Add-Member -NotePropertyName RecIterFlags -NotePropertyValue $rFlags -Force
                    $self | Add-Member -NotePropertyName RecIterStack -NotePropertyValue ([System.Collections.Generic.List[object]]::new()) -Force
                    return $null
                }
                'RecursiveIteratorIterator::rewind' {
                    $stk = $self.RecIterStack
                    $stk.Clear()
                    $mode = [long]$self.RecIterMode
                    $rootIter = $self.RecIterRoot
                    [void](Invoke-PhpMethod $rootIter 'rewind' @())
                    if (Is-Truthy (Invoke-PhpMethod $rootIter 'valid' @())) {
                        [void]$stk.Add([pscustomobject]@{ Iter=$rootIter; Descended=$false })
                        while ($stk.Count -gt 0) {
                            $top = $stk[$stk.Count - 1]
                            if (-not (Is-Truthy (Invoke-PhpMethod $top.Iter 'valid' @()))) {
                                $stk.RemoveAt($stk.Count - 1)
                                continue
                            }
                            if ($mode -eq 1) { break }
                            if (-not $top.Descended -and (Is-Truthy (Invoke-PhpMethod $top.Iter 'hasChildren' @()))) {
                                $top.Descended = $true
                                $ch = Invoke-PhpMethod $top.Iter 'getChildren' @()
                                if (Is-PhpObject $ch) {
                                    [void](Invoke-PhpMethod $ch 'rewind' @())
                                    if (Is-Truthy (Invoke-PhpMethod $ch 'valid' @())) {
                                        [void]$stk.Add([pscustomobject]@{ Iter=$ch; Descended=$false })
                                        continue
                                    }
                                }
                            }
                            if ($mode -eq 2 -or -not (Is-Truthy (Invoke-PhpMethod $top.Iter 'hasChildren' @()))) { break }
                            [void](Invoke-PhpMethod $top.Iter 'next' @())
                            $top.Descended = $false
                        }
                    }
                    return $null
                }
                'RecursiveIteratorIterator::valid' {
                    return ($self.RecIterStack.Count -gt 0)
                }
                'RecursiveIteratorIterator::current' {
                    if ($self.RecIterStack.Count -eq 0) { return $null }
                    $top = $self.RecIterStack[$self.RecIterStack.Count - 1]
                    return (Invoke-PhpMethod $top.Iter 'current' @())
                }
                'RecursiveIteratorIterator::key' {
                    if ($self.RecIterStack.Count -eq 0) { return $null }
                    $top = $self.RecIterStack[$self.RecIterStack.Count - 1]
                    return (Invoke-PhpMethod $top.Iter 'key' @())
                }
                'RecursiveIteratorIterator::next' {
                    $stk = $self.RecIterStack
                    $mode = [long]$self.RecIterMode
                    if ($stk.Count -eq 0) { return $null }
                    if ($mode -eq 1) {
                        $top = $stk[$stk.Count - 1]
                        if (-not $top.Descended -and (Is-Truthy (Invoke-PhpMethod $top.Iter 'hasChildren' @()))) {
                            $top.Descended = $true
                            $ch = Invoke-PhpMethod $top.Iter 'getChildren' @()
                            if (Is-PhpObject $ch) {
                                [void](Invoke-PhpMethod $ch 'rewind' @())
                                if (Is-Truthy (Invoke-PhpMethod $ch 'valid' @())) {
                                    [void]$stk.Add([pscustomobject]@{ Iter=$ch; Descended=$false })
                                    return $null
                                }
                            }
                        }
                    }
                    while ($stk.Count -gt 0) {
                        $top = $stk[$stk.Count - 1]
                        [void](Invoke-PhpMethod $top.Iter 'next' @())
                        $top.Descended = $false
                        if (Is-Truthy (Invoke-PhpMethod $top.Iter 'valid' @())) {
                            if ($mode -eq 1) { break }
                            while ($stk.Count -gt 0) {
                                $curF = $stk[$stk.Count - 1]
                                if (-not (Is-Truthy (Invoke-PhpMethod $curF.Iter 'valid' @()))) {
                                    $stk.RemoveAt($stk.Count - 1)
                                    continue
                                }
                                if (-not $curF.Descended -and (Is-Truthy (Invoke-PhpMethod $curF.Iter 'hasChildren' @()))) {
                                    $curF.Descended = $true
                                    $ch2 = Invoke-PhpMethod $curF.Iter 'getChildren' @()
                                    if (Is-PhpObject $ch2) {
                                        [void](Invoke-PhpMethod $ch2 'rewind' @())
                                        if (Is-Truthy (Invoke-PhpMethod $ch2 'valid' @())) {
                                            [void]$stk.Add([pscustomobject]@{ Iter=$ch2; Descended=$false })
                                            continue
                                        }
                                    }
                                }
                                if ($mode -eq 2 -or -not (Is-Truthy (Invoke-PhpMethod $curF.Iter 'hasChildren' @()))) { break }
                                [void](Invoke-PhpMethod $curF.Iter 'next' @())
                                $curF.Descended = $false
                            }
                            if ($stk.Count -gt 0) { break }
                        } else {
                            $stk.RemoveAt($stk.Count - 1)
                            if ($mode -eq 2 -and $stk.Count -gt 0) { break }
                        }
                    }
                    return $null
                }
                'RecursiveIteratorIterator::getInnerIterator' {
                    if ($self.RecIterStack.Count -gt 0) { return $self.RecIterStack[$self.RecIterStack.Count - 1].Iter }
                    return $self.RecIterRoot
                }
                'RecursiveIteratorIterator::getDepth' {
                    if ($self.RecIterStack.Count -eq 0) { return [long]0 }
                    return [long]($self.RecIterStack.Count - 1)
                }
                'RecursiveIteratorIterator::getSubIterator' {
                    $lvl = if ($evalArgs.Count -ge 3 -and $null -ne $evalArgs[2]) { [int]$evalArgs[2] } else { $self.RecIterStack.Count - 1 }
                    if ($lvl -lt 0 -or $lvl -ge $self.RecIterStack.Count) { return $null }
                    return $self.RecIterStack[$lvl].Iter
                }
                'SplDoublyLinkedList::push' {
                    $dl = $self.PrivateProps['SplDoublyLinkedList::dllist']
                    Set-PhpArrayItem $dl $null $evalArgs[2] $true
                    return $null
                }
                'SplDoublyLinkedList::pop' {
                    $dl = $self.PrivateProps['SplDoublyLinkedList::dllist']
                    if ($dl.Items.Count -eq 0) { Throw-PhpError 'RuntimeException' 'Can''t pop from an empty datastructure' }
                    $keys = @($dl.Items.Keys)
                    $lk = $keys[$keys.Count - 1]
                    $lv = $dl.Items[$lk]
                    Remove-PhpTraversalEntry $dl $lk
                    $dl.Items.Remove($lk)
                    return $lv
                }
                'SplDoublyLinkedList::shift' {
                    $dl = $self.PrivateProps['SplDoublyLinkedList::dllist']
                    if ($dl.Items.Count -eq 0) { Throw-PhpError 'RuntimeException' 'Can''t shift from an empty datastructure' }
                    $vals = New-PhpArray
                    $firstVal = $null
                    $idx = 0
                    foreach ($k in $dl.Items.Keys) {
                        if ($idx -eq 0) { $firstVal = $dl.Items[$k] }
                        else { Set-PhpArrayItem $vals $null $dl.Items[$k] $true }
                        $idx++
                    }
                    $self.PrivateProps['SplDoublyLinkedList::dllist'] = $vals
                    return $firstVal
                }
                'SplDoublyLinkedList::unshift' {
                    $dl = $self.PrivateProps['SplDoublyLinkedList::dllist']
                    $vals = New-PhpArray
                    Set-PhpArrayItem $vals $null $evalArgs[2] $true
                    foreach ($k in $dl.Items.Keys) {
                        Set-PhpArrayItem $vals $null $dl.Items[$k] $true
                    }
                    $self.PrivateProps['SplDoublyLinkedList::dllist'] = $vals
                    return $null
                }
                'SplDoublyLinkedList::top' {
                    $dl = $self.PrivateProps['SplDoublyLinkedList::dllist']
                    if ($dl.Items.Count -eq 0) { Throw-PhpError 'RuntimeException' 'Can''t peek at an empty datastructure' }
                    $keys = @($dl.Items.Keys)
                    return $dl.Items[$keys[$keys.Count - 1]]
                }
                'SplDoublyLinkedList::bottom' {
                    $dl = $self.PrivateProps['SplDoublyLinkedList::dllist']
                    if ($dl.Items.Count -eq 0) { Throw-PhpError 'RuntimeException' 'Can''t peek at an empty datastructure' }
                    foreach ($k in $dl.Items.Keys) { return $dl.Items[$k] }
                }
                'SplDoublyLinkedList::count' {
                    return [long]$self.PrivateProps['SplDoublyLinkedList::dllist'].Items.Count
                }
                'SplDoublyLinkedList::isEmpty' {
                    return ($self.PrivateProps['SplDoublyLinkedList::dllist'].Items.Count -eq 0)
                }
                'SplDoublyLinkedList::setIteratorMode' {
                    $m = [long]$evalArgs[2]
                    $self.PrivateProps['SplDoublyLinkedList::flags'] = $m
                    return $m
                }
                'SplDoublyLinkedList::getIteratorMode' {
                    return [long]$self.PrivateProps['SplDoublyLinkedList::flags']
                }
                'SplDoublyLinkedList::rewind' {
                    $dl = $self.PrivateProps['SplDoublyLinkedList::dllist']
                    $flags = [long]$self.PrivateProps['SplDoublyLinkedList::flags']
                    $pos = if (($flags -band 2) -ne 0) { $dl.Items.Count - 1 } else { 0 }
                    $self | Add-Member -NotePropertyName DllCursor -NotePropertyValue ([int]$pos) -Force
                    return $null
                }
                'SplDoublyLinkedList::valid' {
                    $dl = $self.PrivateProps['SplDoublyLinkedList::dllist']
                    $cur = if ($self.PSObject.Properties['DllCursor']) { [int]$self.DllCursor } else { 0 }
                    return ($cur -ge 0 -and $cur -lt $dl.Items.Count)
                }
                'SplDoublyLinkedList::current' {
                    $dl = $self.PrivateProps['SplDoublyLinkedList::dllist']
                    $cur = if ($self.PSObject.Properties['DllCursor']) { [int]$self.DllCursor } else { 0 }
                    if ($cur -lt 0 -or $cur -ge $dl.Items.Count) { return $null }
                    $vals = @($dl.Items.Values)
                    return $vals[$cur]
                }
                'SplDoublyLinkedList::key' {
                    $cur = if ($self.PSObject.Properties['DllCursor']) { [int]$self.DllCursor } else { 0 }
                    return [long]$cur
                }
                'SplDoublyLinkedList::next' {
                    $flags = [long]$self.PrivateProps['SplDoublyLinkedList::flags']
                    $cur = if ($self.PSObject.Properties['DllCursor']) { [int]$self.DllCursor } else { 0 }
                    $self.DllCursor = if (($flags -band 2) -ne 0) { $cur - 1 } else { $cur + 1 }
                    return $null
                }
                'SplDoublyLinkedList::offsetExists' {
                    $idx = [long]$evalArgs[2]
                    return ($idx -ge 0 -and $idx -lt $self.PrivateProps['SplDoublyLinkedList::dllist'].Items.Count)
                }
                'SplDoublyLinkedList::offsetGet' {
                    $dl = $self.PrivateProps['SplDoublyLinkedList::dllist']
                    $idx = [int]$evalArgs[2]
                    if ($idx -lt 0 -or $idx -ge $dl.Items.Count) { Throw-PhpError 'OutOfRangeException' 'Offset invalid or out of range' }
                    $vals = @($dl.Items.Values)
                    return $vals[$idx]
                }
                'SplDoublyLinkedList::offsetSet' {
                    $dl = $self.PrivateProps['SplDoublyLinkedList::dllist']
                    if ($null -eq $evalArgs[2]) { Set-PhpArrayItem $dl $null $evalArgs[3] $true; return $null }
                    $idx = [int]$evalArgs[2]
                    if ($idx -lt 0 -or $idx -ge $dl.Items.Count) { Throw-PhpError 'OutOfRangeException' 'Offset invalid or out of range' }
                    $keys = @($dl.Items.Keys)
                    $dl.Items[$keys[$idx]] = Copy-PhpValue $evalArgs[3]
                    return $null
                }
                'SplDoublyLinkedList::offsetUnset' {
                    $dl = $self.PrivateProps['SplDoublyLinkedList::dllist']
                    $idx = [int]$evalArgs[2]
                    if ($idx -lt 0 -or $idx -ge $dl.Items.Count) { Throw-PhpError 'OutOfRangeException' 'Offset invalid or out of range' }
                    $newArr = New-PhpArray
                    $i = 0
                    foreach ($k in $dl.Items.Keys) {
                        if ($i -ne $idx) { Set-PhpArrayItem $newArr $null $dl.Items[$k] $true }
                        $i++
                    }
                    $self.PrivateProps['SplDoublyLinkedList::dllist'] = $newArr
                    return $null
                }
                'SplDoublyLinkedList::serialize' {
                    $flags = [long]$self.PrivateProps['SplDoublyLinkedList::flags']
                    $dl = $self.PrivateProps['SplDoublyLinkedList::dllist']
                    $sb = [System.Text.StringBuilder]::new('i:' + $flags + ';')
                    foreach ($v in $dl.Items.Values) {
                        $sv = To-PhpText (Invoke-PhpFunction 'serialize' @($v))
                        [void]$sb.Append(':' + $sv)
                    }
                    return (To-PhpBytes ($sb.ToString()))
                }
                'SplDoublyLinkedList::unserialize' {
                    $raw = To-PhpText $evalArgs[2]
                    $colonIdx = $raw.IndexOf(':')
                    $semiIdx = $raw.IndexOf(';')
                    if ($colonIdx -ge 0 -and $semiIdx -gt $colonIdx) {
                        $self.PrivateProps['SplDoublyLinkedList::flags'] = [long]::Parse($raw.Substring($colonIdx + 1, $semiIdx - $colonIdx - 1), [Globalization.CultureInfo]::InvariantCulture)
                        $rest = $raw.Substring($semiIdx + 1)
                        $newArr = New-PhpArray
                        $pos = 0
                        while ($pos -lt $rest.Length -and $rest[$pos] -ceq ':') {
                            $pos++
                            $sub = Invoke-PhpFunction 'unserialize' @((To-PhpBytes $rest.Substring($pos)))
                            Set-PhpArrayItem $newArr $null $sub $true
                            $serSub = To-PhpText (Invoke-PhpFunction 'serialize' @($sub))
                            $pos += $serSub.Length
                        }
                        $self.PrivateProps['SplDoublyLinkedList::dllist'] = $newArr
                    }
                    return $null
                }
                'ArrayIterator::rewind' {
                    $self.ArrayKeys = @($self.ArrayData.Items.Keys)
                    $self.ArrayCursor = [int]0
                    return $null
                }
                'ArrayIterator::valid' {
                    return ($self.ArrayCursor -ge 0 -and $self.ArrayCursor -lt $self.ArrayKeys.Length)
                }
                'ArrayIterator::current' {
                    if ($self.ArrayCursor -lt 0 -or $self.ArrayCursor -ge $self.ArrayKeys.Length) { return $null }
                    $k = $self.ArrayKeys[$self.ArrayCursor]
                    if (-not $self.ArrayData.Items.Contains($k)) { return $null }
                    $v = $self.ArrayData.Items[$k]
                    if (Is-PhpRefCell $v) { return $v.Value }
                    return $v
                }
                'ArrayIterator::key' {
                    if ($self.ArrayCursor -lt 0 -or $self.ArrayCursor -ge $self.ArrayKeys.Length) { return $null }
                    return (Get-PhpKeyValue $self.ArrayKeys[$self.ArrayCursor])
                }
                'ArrayIterator::next' {
                    $self.ArrayCursor++
                    return $null
                }
                'ArrayIterator::seek' {
                    $pos = [int]$evalArgs[2]
                    if ($pos -lt 0 -or $pos -ge $self.ArrayKeys.Length) {
                        Throw-PhpError 'OutOfBoundsException' ('Seek position ' + $pos + ' is out of range')
                    }
                    $self.ArrayCursor = $pos
                    return $null
                }
                'ArrayObject::__construct' {
                    $src = if ($evalArgs.Count -ge 3) { $evalArgs[2] } else { New-PhpArray }
                    $arr = ConvertTo-PhpContainerArray $src 'ArrayObject::__construct'
                    $flags = if ($evalArgs.Count -ge 4) { [long]$evalArgs[3] } else { [long]0 }
                    $iterCls = if ($evalArgs.Count -ge 5) { (Get-PhpHostText $evalArgs[4]).TrimStart('\') } else { 'ArrayIterator' }
                    $self | Add-Member -NotePropertyName ArrayData -NotePropertyValue $arr -Force
                    $self | Add-Member -NotePropertyName AoFlags -NotePropertyValue $flags -Force
                    $self | Add-Member -NotePropertyName IteratorClass -NotePropertyValue $iterCls -Force
                    return $null
                }
                'ArrayObject::getIterator' {
                    $iterName = if ($self.PSObject.Properties['IteratorClass'] -and -not [string]::IsNullOrEmpty([string]$self.IteratorClass)) { [string]$self.IteratorClass } else { 'ArrayIterator' }
                    return (Invoke-PhpExpr ([pscustomobject]@{
                        Kind='new'; Name=$iterName
                        Args=@([pscustomobject]@{ Kind='literal'; Value=$self.ArrayData })
                    }))
                }
                'ArrayObject::exchangeArray' {
                    $old = Copy-PhpValue $self.ArrayData
                    $self.ArrayData = ConvertTo-PhpContainerArray $evalArgs[2] 'ArrayObject::exchangeArray'
                    return $old
                }
                'ArrayObject::__debugInfo' {
                    $dbg = New-PhpArray
                    foreach ($pk in $self.Props.Keys) {
                        Set-PhpArrayItem $dbg $pk (Copy-PhpValue $self.Props[$pk]) $false
                    }
                    $privStorageKey = ([string][char]0) + 'ArrayObject' + ([string][char]0) + 'storage'
                    Set-PhpArrayItem $dbg (To-PhpBytes $privStorageKey) $self.ArrayData $false
                    return $dbg
                }
                'ArrayIterator::__debugInfo' {
                    $dbgAi = New-PhpArray
                    foreach ($pk in $self.Props.Keys) {
                        Set-PhpArrayItem $dbgAi $pk (Copy-PhpValue $self.Props[$pk]) $false
                    }
                    $privAiStorageKey = ([string][char]0) + 'ArrayIterator' + ([string][char]0) + 'storage'
                    Set-PhpArrayItem $dbgAi (To-PhpBytes $privAiStorageKey) $self.ArrayData $false
                    return $dbgAi
                }
                'ArrayContainer::offsetExists' {
                    $k = $evalArgs[2]
                    if ((Is-PhpArray $k) -or ((Is-PhpObject $k) -and -not ($k.PSObject.Properties['IsPhpResource'] -and [bool]$k.IsPhpResource))) {
                        Throw-PhpError 'TypeError' ('Cannot access offset of type ' + (Get-PhpBuiltinTypeName $k) + ' in isset or empty')
                    }
                    $ek = To-PhpKey $k $false (Format-PhpClassDisplayName $self.Class)
                    if (-not $self.ArrayData.Items.Contains($ek)) { return $false }
                    $ev = $self.ArrayData.Items[$ek]
                    if (Is-PhpRefCell $ev) { $ev = $ev.Value }
                    return ($null -ne $ev)
                }
                'ArrayContainer::offsetGet' {
                    $k = $evalArgs[2]
                    if ((Is-PhpArray $k) -or ((Is-PhpObject $k) -and -not ($k.PSObject.Properties['IsPhpResource'] -and [bool]$k.IsPhpResource))) {
                        Throw-PhpError 'TypeError' ('Cannot access offset of type ' + (Get-PhpBuiltinTypeName $k) + ' on ' + (Format-PhpClassDisplayName $self.Class))
                    }
                    return (Get-PhpArrayItem $self.ArrayData $k)
                }
                'ArrayContainer::offsetSet' {
                    $k = $evalArgs[2]; $v = $evalArgs[3]
                    if ($null -eq $k) { Set-PhpArrayItem $self.ArrayData $null $v $true }
                    else {
                        if ((Is-PhpArray $k) -or ((Is-PhpObject $k) -and -not ($k.PSObject.Properties['IsPhpResource'] -and [bool]$k.IsPhpResource))) {
                            Throw-PhpError 'TypeError' ('Cannot access offset of type ' + (Get-PhpBuiltinTypeName $k) + ' on ' + (Format-PhpClassDisplayName $self.Class))
                        }
                        Set-PhpArrayItem $self.ArrayData $k $v $false
                    }
                    if ($self.PSObject.Properties['ArrayKeys']) { $self.ArrayKeys = @($self.ArrayData.Items.Keys) }
                    return $null
                }
                'ArrayContainer::offsetUnset' {
                    $k = $evalArgs[2]
                    if ((Is-PhpArray $k) -or ((Is-PhpObject $k) -and -not ($k.PSObject.Properties['IsPhpResource'] -and [bool]$k.IsPhpResource))) {
                        Throw-PhpError 'TypeError' ('Cannot unset offset of type ' + (Get-PhpBuiltinTypeName $k) + ' on ' + (Format-PhpClassDisplayName $self.Class))
                    }
                    $ek = To-PhpKey $k $false (Format-PhpClassDisplayName $self.Class)
                    if ($self.ArrayData.Items.Contains($ek)) {
                        Separate-PhpReferenceBacking $self.ArrayData
                        Remove-PhpTraversalEntry $self.ArrayData $ek
                        $self.ArrayData.Items.Remove($ek)
                    }
                    if ($self.PSObject.Properties['ArrayKeys']) { $self.ArrayKeys = @($self.ArrayData.Items.Keys) }
                    return $null
                }
                'ArrayContainer::count' {
                    return [long]$self.ArrayData.Items.Count
                }
                'ArrayContainer::getArrayCopy' {
                    return (Copy-PhpValue $self.ArrayData)
                }
                'ArrayContainer::append' {
                    Set-PhpArrayItem $self.ArrayData $null $evalArgs[2] $true
                    if ($self.PSObject.Properties['ArrayKeys']) { $self.ArrayKeys = @($self.ArrayData.Items.Keys) }
                    return $null
                }
                'DateTimeZone::__construct' {
                    $tzStr = Get-PhpHostText $evalArgs[2]
                    $self.Props['timezone'] = To-PhpBytes $tzStr
                    $self.Props['timezone_type'] = [long]3
                    return $null
                }
                'DateTime::__construct' {
                    $dtRaw = if ($evalArgs.Count -ge 3 -and $null -ne $evalArgs[2]) { Get-PhpHostText $evalArgs[2] } else { 'now' }
                    $tzObj = if ($evalArgs.Count -ge 4) { $evalArgs[3] } else { $null }
                    $tzName = if (Is-PhpObject $tzObj) { Get-PhpHostText $tzObj.Props['timezone'] } elseif ($state.ContainsKey('Timezone') -and -not [string]::IsNullOrEmpty([string]$state.Timezone)) { [string]$state.Timezone } else { 'UTC' }
                    $dto = [DateTimeOffset]::UtcNow
                    if ($dtRaw -ine 'now' -and -not [string]::IsNullOrWhiteSpace($dtRaw)) {
                        $cleanDt = $dtRaw -replace '\s+(GMT|UTC)$', ' +00:00'
                        $parsedDto = [DateTimeOffset]::MinValue
                        if ([DateTimeOffset]::TryParse($cleanDt, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AssumeUniversal, [ref]$parsedDto)) {
                            $dto = $parsedDto
                        } elseif ($cleanDt -cmatch '^@(-?\d+)$') {
                            $dto = [DateTimeOffset]::FromUnixTimeSeconds([long]$Matches[1])
                        } elseif ($cleanDt -imatch '^(today|tomorrow|yesterday|now)$|^[+-]?\d+\s*(seconds?|minutes?|hours?|days?|weeks?|months?|years?)$') {
                            $dto = [DateTimeOffset]::UtcNow
                        } else {
                            $badPos = 0
                            if ($dtRaw -cmatch '^(\d{4})-(\d{2})-(\d{2})') {
                                $dtY = [int]$Matches[1]; $dtM = [int]$Matches[2]; $dtD = [int]$Matches[3]
                                if ($dtM -lt 1 -or $dtM -gt 12) {
                                    $badPos = 6
                                } else {
                                    $maxD = if ($dtY -ge 1 -and $dtY -le 9999) { [DateTime]::DaysInMonth($dtY, $dtM) } else { 31 }
                                    if ($dtD -lt 1 -or $dtD -gt $maxD) { $badPos = 9 }
                                }
                            }
                            $badChar = if ($dtRaw.Length -gt $badPos) { $dtRaw[$badPos] } elseif ($dtRaw.Length -gt 0) { $dtRaw[0] } else { ' ' }
                            Throw-PhpError 'Exception' ('Failed to parse time string (' + $dtRaw + ') at position ' + $badPos + ' (' + $badChar + '): Unexpected character')
                        }
                    }
                    $self.Props['date'] = To-PhpBytes ($dto.ToString('yyyy-MM-dd HH:mm:ss.ffffff', [Globalization.CultureInfo]::InvariantCulture))
                    $self.Props['timezone_type'] = [long]3
                    $self.Props['timezone'] = To-PhpBytes $tzName
                    $self | Add-Member -NotePropertyName DtOffset -NotePropertyValue $dto -Force
                    return $null
                }
                'DateTime::format' {
                    $fmtStr = Get-PhpHostText $evalArgs[2]
                    $dto = if ($self.PSObject.Properties['DtOffset']) { [DateTimeOffset]$self.DtOffset } else { [DateTimeOffset]::UtcNow }
                    $sb = [Text.StringBuilder]::new()
                    for ($fi = 0; $fi -lt $fmtStr.Length; $fi++) {
                        $fc = $fmtStr[$fi]
                        if ($fc -ceq '\' -and $fi + 1 -lt $fmtStr.Length) { [void]$sb.Append($fmtStr[++$fi]); continue }
                        switch -CaseSensitive ([string]$fc) {
                            'Y' { [void]$sb.Append($dto.ToString('yyyy', [Globalization.CultureInfo]::InvariantCulture)) }
                            'y' { [void]$sb.Append($dto.ToString('yy', [Globalization.CultureInfo]::InvariantCulture)) }
                            'm' { [void]$sb.Append($dto.ToString('MM', [Globalization.CultureInfo]::InvariantCulture)) }
                            'd' { [void]$sb.Append($dto.ToString('dd', [Globalization.CultureInfo]::InvariantCulture)) }
                            'H' { [void]$sb.Append($dto.ToString('HH', [Globalization.CultureInfo]::InvariantCulture)) }
                            'i' { [void]$sb.Append($dto.ToString('mm', [Globalization.CultureInfo]::InvariantCulture)) }
                            's' { [void]$sb.Append($dto.ToString('ss', [Globalization.CultureInfo]::InvariantCulture)) }
                            'c' { [void]$sb.Append($dto.ToString('yyyy-MM-ddTHH:mm:sszzz', [Globalization.CultureInfo]::InvariantCulture)) }
                            'U' { [void]$sb.Append(([long][Math]::Floor(($dto.ToUniversalTime() - [DateTimeOffset]::new(1970,1,1,0,0,0,[TimeSpan]::Zero)).TotalSeconds)).ToString([Globalization.CultureInfo]::InvariantCulture)) }
                            default { [void]$sb.Append($fc) }
                        }
                    }
                    return (To-PhpBytes $sb.ToString())
                }
                'DateTime::getTimestamp' {
                    $dto = if ($self.PSObject.Properties['DtOffset']) { [DateTimeOffset]$self.DtOffset } else { [DateTimeOffset]::UtcNow }
                    return [long][Math]::Floor(($dto.ToUniversalTime() - [DateTimeOffset]::new(1970,1,1,0,0,0,[TimeSpan]::Zero)).TotalSeconds)
                }
                'DateTime::getTimezone' {
                    $tz = Get-PhpHostText $self.Props['timezone']
                    return (Invoke-PhpExpr ([pscustomobject]@{ Kind='new'; Name='DateTimeZone'; Args=@([pscustomobject]@{ Kind='literal'; Value=(To-PhpBytes $tz) }) }))
                }
                'DateTime::getOffset' {
                    $dto = if ($self.PSObject.Properties['DtOffset']) { [DateTimeOffset]$self.DtOffset } else { [DateTimeOffset]::UtcNow }
                    return [long]$dto.Offset.TotalSeconds
                }
                'DateInterval::__construct' {
                    return $null
                }
                'DateInterval::format' {
                    $fmt = Get-PhpHostText $evalArgs[2]
                    $out = $fmt.Replace('%Y', ([int]$self.Props['y']).ToString('D2')).Replace('%y', [string]$self.Props['y']).Replace('%m', [string]$self.Props['m']).Replace('%d', [string]$self.Props['d']).Replace('%h', [string]$self.Props['h']).Replace('%i', [string]$self.Props['i']).Replace('%s', [string]$self.Props['s']).Replace('%a', [string]$self.Props['days']).Replace('%R', $(if ([long]$self.Props['invert'] -eq 1) { '-' } else { '+' })).Replace('%r', $(if ([long]$self.Props['invert'] -eq 1) { '-' } else { '' }))
                    return (To-PhpBytes $out)
                }
                'DateTime::diff' {
                    $targetObj = $evalArgs[2]
                    $absFlag = if ($evalArgs.Count -ge 4 -and $null -ne $evalArgs[3]) { [bool]$evalArgs[3] } else { $false }
                    $dto1 = if ($self.PSObject.Properties['DtOffset']) { [DateTimeOffset]$self.DtOffset } else { [DateTimeOffset]::UtcNow }
                    $dto2 = if ((Is-PhpObject $targetObj) -and $targetObj.PSObject.Properties['DtOffset']) { [DateTimeOffset]$targetObj.DtOffset } else { [DateTimeOffset]::UtcNow }
                    $u1 = $dto1.UtcDateTime
                    $u2 = $dto2.UtcDateTime
                    $invert = [long]0
                    if ($u2 -lt $u1) {
                        $invert = if ($absFlag) { [long]0 } else { [long]1 }
                        $tmpU = $u1; $u1 = $u2; $u2 = $tmpU
                    }
                    $totalDays = [long][Math]::Floor(($u2 - $u1).TotalDays)
                    $yrs = $u2.Year - $u1.Year
                    $mos = $u2.Month - $u1.Month
                    $dys = $u2.Day - $u1.Day
                    $hrs = $u2.Hour - $u1.Hour
                    $mns = $u2.Minute - $u1.Minute
                    $scs = $u2.Second - $u1.Second
                    if ($scs -lt 0) { $scs += 60; $mns-- }
                    if ($mns -lt 0) { $mns += 60; $hrs-- }
                    if ($hrs -lt 0) { $hrs += 24; $dys-- }
                    if ($dys -lt 0) {
                        $prevMonth = $u2.AddMonths(-1)
                        $dys += [DateTime]::DaysInMonth($prevMonth.Year, $prevMonth.Month)
                        $mos--
                    }
                    if ($mos -lt 0) { $mos += 12; $yrs-- }
                    $iv = Invoke-PhpExpr ([pscustomobject]@{ Kind='new'; Name='DateInterval'; Args=@() })
                    $iv.Props['y'] = [long]$yrs
                    $iv.Props['m'] = [long]$mos
                    $iv.Props['d'] = [long]$dys
                    $iv.Props['h'] = [long]$hrs
                    $iv.Props['i'] = [long]$mns
                    $iv.Props['s'] = [long]$scs
                    $iv.Props['f'] = [double]0.0
                    $iv.Props['invert'] = $invert
                    $iv.Props['days'] = $totalDays
                    return $iv
                }
                'DateTimeImmutable::setTimestamp' {
                    $ts = [long]$evalArgs[2]
                    $origOffset = if ($self.PSObject.Properties['DtOffset']) { ([DateTimeOffset]$self.DtOffset).Offset } else { [TimeSpan]::Zero }
                    $newDto = [DateTimeOffset]::FromUnixTimeSeconds($ts).ToOffset($origOffset)
                    $tzStr = Get-PhpHostText $self.Props['timezone']
                    $cloneDt = Invoke-PhpExpr ([pscustomobject]@{ Kind='new'; Name='DateTimeImmutable'; Args=@([pscustomobject]@{Kind='literal';Value=(To-PhpBytes 'now')}) })
                    $cloneDt.Props['date'] = To-PhpBytes ($newDto.ToString('yyyy-MM-dd HH:mm:ss.ffffff', [Globalization.CultureInfo]::InvariantCulture))
                    $cloneDt.Props['timezone'] = To-PhpBytes $tzStr
                    $cloneDt | Add-Member -NotePropertyName DtOffset -NotePropertyValue $newDto -Force
                    return $cloneDt
                }
                'Closure::getCurrent' {
                    if ($state.ActiveClosureStack.Count -eq 0) {
                        Throw-PhpError 'Error' 'Current function is not a closure'
                    }
                    return $state.ActiveClosureStack[$state.ActiveClosureStack.Count - 1]
                }
                'Uri\Rfc3986\Uri::parse' {
                    $uriArg = $evalArgs[1]
                    $baseArg = if ($evalArgs.Count -ge 3) { $evalArgs[2] } else { $null }
                    $parsed = Invoke-PhpNativeUriParse $false $uriArg $baseArg
                    if ($null -eq $parsed -or -not [bool]$parsed.ok) { return $null }
                    return (New-PhpUriObjectFromData 'Uri\Rfc3986\Uri' $parsed)
                }
                'Uri\Rfc3986\Uri::__construct' {
                    if ($self.PSObject.Properties['UriData']) {
                        Throw-PhpError 'Error' 'Cannot modify readonly object of class Uri\Rfc3986\Uri'
                    }
                    $uriArg = $evalArgs[2]
                    $baseArg = if ($evalArgs.Count -ge 4) { $evalArgs[3] } else { $null }
                    $parsed = Invoke-PhpNativeUriParse $false $uriArg $baseArg
                    if ($null -eq $parsed -or -not [bool]$parsed.ok) {
                        $errDetail = if ($null -ne $parsed -and $null -ne $parsed.error) { [string]$parsed.error } else { '' }
                        $msg = if ($errDetail -in @('The specified base URI must be absolute', 'The port is out of range')) { $errDetail } else { 'The specified URI is malformed' }
                        Throw-PhpError 'Uri\InvalidUriException' $msg
                    }
                    $self | Add-Member -NotePropertyName UriData -NotePropertyValue $parsed -Force
                    return $null
                }
                'Uri\Rfc3986\Uri::get' {
                    $field = Get-PhpHostText $evalArgs[2]
                    if ($state.MemoryLimitBytes -ge 0 -and $field -in @('path','norm_str')) {
                        $rpStr = [string]$self.UriData.raw_path
                        if ($rpStr.Length -gt 65536) {
                            $sc = 0
                            foreach ($ch in $rpStr.ToCharArray()) { if ($ch -eq '/') { $sc++ } }
                            if ($sc -gt 100000) { Add-PhpMemoryAllocation ([long]$sc * 48) }
                        }
                    }
                    $v = $self.UriData.$field
                    if ($null -eq $v) { return $null }
                    return (To-PhpBytes ([string]$v))
                }
                'Uri\Rfc3986\Uri::getPort' {
                    $v = $self.UriData.port
                    if ($null -eq $v) { return $null }
                    return [long]$v
                }
                'Uri\Rfc3986\Uri::getUserInfo' {
                    $isRaw = [bool]$evalArgs[2]
                    $u = if ($isRaw) { $self.UriData.raw_username } else { $self.UriData.username }
                    $p = if ($isRaw) { $self.UriData.raw_password } else { $self.UriData.password }
                    if ($null -eq $u) { return $null }
                    $res = [string]$u
                    if ($null -ne $p -and (-not [string]::IsNullOrEmpty([string]$p) -or ($self.UriData.PSObject.Properties['has_password_colon'] -and [bool]$self.UriData.has_password_colon))) {
                        $res += ':' + [string]$p
                    }
                    return (To-PhpBytes $res)
                }
                'Uri\Rfc3986\Uri::resolve' {
                    $relUri = $evalArgs[2]
                    $parsed = Invoke-PhpNativeUriParse $false $relUri $self
                    if ($null -eq $parsed -or -not [bool]$parsed.ok) {
                        $errDetail = if ($null -ne $parsed -and $null -ne $parsed.error) { [string]$parsed.error } else { '' }
                        $msg = if ($errDetail -in @('The specified base URI must be absolute', 'The port is out of range')) { $errDetail } else { 'The specified URI is malformed' }
                        Throw-PhpError 'Uri\InvalidUriException' $msg
                    }
                    return (New-PhpUriObjectFromData 'Uri\Rfc3986\Uri' $parsed)
                }
                'Uri\Rfc3986\Uri::equals' {
                    $other = $evalArgs[2]
                    $mode = $evalArgs[3]
                    if (-not (Is-PhpObject $other) -or $other.Class -cne 'Uri\Rfc3986\Uri') { return $false }
                    if ($state.MemoryLimitBytes -ge 0 -and [string]$self.UriData.raw_path -and ([string]$self.UriData.raw_path).Length -gt 65536) {
                        $scTot = 0L
                        foreach ($rpPart in @([string]$self.UriData.raw_path, [string]$other.UriData.raw_path)) {
                            foreach ($ch in $rpPart.ToCharArray()) { if ($ch -eq '/') { $scTot++ } }
                        }
                        if ($scTot -gt 100000) { Add-PhpMemoryAllocation ($scTot * 40) }
                    }
                    $incFrag = ($null -ne $mode -and $mode.PSObject.Properties['EnumCase'] -and [string]$mode.EnumCase -ceq 'IncludeFragment')
                    $s1 = if ($self.UriData.PSObject.Properties['eq_str']) { [string]$self.UriData.eq_str } else { [string]$self.UriData.norm_str }
                    $s2 = if ($other.UriData.PSObject.Properties['eq_str']) { [string]$other.UriData.eq_str } else { [string]$other.UriData.norm_str }
                    if (-not $incFrag) {
                        $h1 = $s1.IndexOf('#'); if ($h1 -ge 0) { $s1 = $s1.Substring(0, $h1) }
                        $h2 = $s2.IndexOf('#'); if ($h2 -ge 0) { $s2 = $s2.Substring(0, $h2) }
                    }
                    return ($s1 -ceq $s2)
                }
                'Uri\Rfc3986\Uri::with' {
                    return (Rebuild-PhpRfc3986RawFromData $self.UriData (Get-PhpHostText $evalArgs[2]) $evalArgs[3])
                }
                'Uri\Rfc3986\Uri::__serialize' {
                    $inner = New-PhpArray
                    Set-PhpArrayItem $inner 'uri' (To-PhpBytes ([string]$self.UriData.raw_str)) $false
                    $outer = New-PhpArray
                    Set-PhpArrayItem $outer ([long]0) $inner $false
                    Set-PhpArrayItem $outer ([long]1) (New-PhpArray) $false
                    return $outer
                }
                'Uri\Rfc3986\Uri::__unserialize' {
                    Restore-PhpUriFromSerializedData $self 'Uri\Rfc3986\Uri' $evalArgs[2]
                    return $null
                }
                'Uri\Rfc3986\Uri::__debugInfo' {
                    $d = $self.UriData
                    $arr = New-PhpArray
                    Set-PhpArrayItem $arr 'scheme' $(if ($null -eq $d.raw_scheme) { $null } else { To-PhpBytes ([string]$d.raw_scheme) }) $false
                    Set-PhpArrayItem $arr 'username' $(if ($null -eq $d.raw_username) { $null } else { To-PhpBytes ([string]$d.raw_username) }) $false
                    Set-PhpArrayItem $arr 'password' $(if ($null -eq $d.raw_password) { $null } else { To-PhpBytes ([string]$d.raw_password) }) $false
                    Set-PhpArrayItem $arr 'host' $(if ($null -eq $d.raw_host) { $null } else { To-PhpBytes ([string]$d.raw_host) }) $false
                    Set-PhpArrayItem $arr 'port' $(if ($null -eq $d.port) { $null } else { [long]$d.port }) $false
                    Set-PhpArrayItem $arr 'path' (To-PhpBytes ([string]$d.raw_path)) $false
                    Set-PhpArrayItem $arr 'query' $(if ($null -eq $d.raw_query) { $null } else { To-PhpBytes ([string]$d.raw_query) }) $false
                    Set-PhpArrayItem $arr 'fragment' $(if ($null -eq $d.raw_fragment) { $null } else { To-PhpBytes ([string]$d.raw_fragment) }) $false
                    return $arr
                }
                'Uri\WhatWg\Url::parse' {
                    $uriArg = $evalArgs[1]
                    $baseArg = if ($evalArgs.Count -ge 3) { $evalArgs[2] } else { $null }
                    $parsed = Invoke-PhpNativeUriParse $true $uriArg $baseArg
                    $errArr = Build-PhpWhatWgErrorsArray $(if ($null -ne $parsed) { $parsed.errors } else { @() })
                    if ($state.Vars.ContainsKey('errors') -and (Is-PhpRefCell $state.Vars['errors'])) {
                        Set-PhpRefCellValue $state.Vars['errors'] $errArr
                    }
                    if ($null -eq $parsed -or -not [bool]$parsed.ok) { return $null }
                    return (New-PhpUriObjectFromData 'Uri\WhatWg\Url' $parsed)
                }
                'Uri\WhatWg\Url::__construct' {
                    if ($self.PSObject.Properties['UriData']) {
                        Throw-PhpError 'Error' 'Cannot modify readonly object of class Uri\WhatWg\Url'
                    }
                    $uriArg = $evalArgs[2]
                    $baseArg = if ($evalArgs.Count -ge 4) { $evalArgs[3] } else { $null }
                    $parsed = Invoke-PhpNativeUriParse $true $uriArg $baseArg
                    $errArr = Build-PhpWhatWgErrorsArray $(if ($null -ne $parsed) { $parsed.errors } else { @() })
                    if ($null -eq $parsed -or -not [bool]$parsed.ok) {
                        $et = if ($null -ne $parsed -and $null -ne $parsed.error_type) { [string]$parsed.error_type } else { 'InvalidUrlUnit' }
                        $ex = Invoke-PhpExpr ([pscustomobject]@{
                            Kind = 'new'; Name = 'Uri\WhatWg\InvalidUrlException'
                            Args = @(
                                [pscustomobject]@{ Kind = 'literal'; Value = (To-PhpBytes ('The specified URI is malformed (' + $et + ')')) },
                                [pscustomobject]@{ Kind = 'literal'; Value = $errArr }
                            )
                        })
                        Throw-PhpObject $ex
                    }
                    if ($state.Vars.ContainsKey('softErrors') -and (Is-PhpRefCell $state.Vars['softErrors'])) {
                        Set-PhpRefCellValue $state.Vars['softErrors'] $errArr
                    }
                    $self | Add-Member -NotePropertyName UriData -NotePropertyValue $parsed -Force
                    return $null
                }
                'Uri\WhatWg\Url::get' {
                    $field = Get-PhpHostText $evalArgs[2]
                    $v = $self.UriData.$field
                    if ($null -eq $v) { return $null }
                    $vs = [string]$v
                    if ($state.MemoryLimitBytes -ge 0 -and $field -ceq 'unicode_str' -and $vs.Length -gt 500000) {
                        Add-PhpMemoryAllocation ([long]$vs.Length * 8)
                    }
                    return (To-PhpBytes $vs)
                }
                'Uri\WhatWg\Url::getUserPass' {
                    $field = Get-PhpHostText $evalArgs[2]
                    $v = $self.UriData.$field
                    if ($null -eq $v) { return $null }
                    return (To-PhpBytes ([string]$v))
                }
                'Uri\WhatWg\Url::getPort' {
                    $v = $self.UriData.port
                    if ($null -eq $v) { return $null }
                    return [long]$v
                }
                'Uri\WhatWg\Url::resolve' {
                    $relUri = $evalArgs[2]
                    $parsed = Invoke-PhpNativeUriParse $true $relUri $self
                    $errArr = Build-PhpWhatWgErrorsArray $(if ($null -ne $parsed) { $parsed.errors } else { @() })
                    if ($null -eq $parsed -or -not [bool]$parsed.ok) {
                        $et = if ($null -ne $parsed -and $null -ne $parsed.error_type) { [string]$parsed.error_type } else { 'InvalidUrlUnit' }
                        $ex = Invoke-PhpExpr ([pscustomobject]@{
                            Kind = 'new'; Name = 'Uri\WhatWg\InvalidUrlException'
                            Args = @(
                                [pscustomobject]@{ Kind = 'literal'; Value = (To-PhpBytes ('The specified URI is malformed (' + $et + ')')) },
                                [pscustomobject]@{ Kind = 'literal'; Value = $errArr }
                            )
                        })
                        Throw-PhpObject $ex
                    }
                    if ($state.Vars.ContainsKey('softErrors') -and (Is-PhpRefCell $state.Vars['softErrors'])) {
                        Set-PhpRefCellValue $state.Vars['softErrors'] $errArr
                    }
                    return (New-PhpUriObjectFromData 'Uri\WhatWg\Url' $parsed)
                }
                'Uri\WhatWg\Url::equals' {
                    $other = $evalArgs[2]
                    $mode = $evalArgs[3]
                    if (-not (Is-PhpObject $other) -or $other.Class -cne 'Uri\WhatWg\Url') { return $false }
                    $incFrag = ($null -ne $mode -and $mode.PSObject.Properties['EnumCase'] -and [string]$mode.EnumCase -ceq 'IncludeFragment')
                    $s1 = [string]$self.UriData.ascii_str
                    $s2 = [string]$other.UriData.ascii_str
                    if (-not $incFrag) {
                        $h1 = $s1.IndexOf('#'); if ($h1 -ge 0) { $s1 = $s1.Substring(0, $h1) }
                        $h2 = $s2.IndexOf('#'); if ($h2 -ge 0) { $s2 = $s2.Substring(0, $h2) }
                    }
                    return ($s1 -ceq $s2)
                }
                'Uri\WhatWg\Url::with' {
                    return (Rebuild-PhpWhatWgFromData $self.UriData (Get-PhpHostText $evalArgs[2]) $evalArgs[3])
                }
                'Uri\WhatWg\Url::__serialize' {
                    $inner = New-PhpArray
                    Set-PhpArrayItem $inner 'uri' (To-PhpBytes ([string]$self.UriData.ascii_str)) $false
                    $outer = New-PhpArray
                    Set-PhpArrayItem $outer ([long]0) $inner $false
                    Set-PhpArrayItem $outer ([long]1) (New-PhpArray) $false
                    return $outer
                }
                'Uri\WhatWg\Url::__unserialize' {
                    Restore-PhpUriFromSerializedData $self 'Uri\WhatWg\Url' $evalArgs[2]
                    return $null
                }
                'Uri\WhatWg\Url::__debugInfo' {
                    $d = $self.UriData
                    $arr = New-PhpArray
                    Set-PhpArrayItem $arr 'scheme' (To-PhpBytes ([string]$d.scheme)) $false
                    Set-PhpArrayItem $arr 'username' $(if ($null -eq $d.username) { $null } else { To-PhpBytes ([string]$d.username) }) $false
                    Set-PhpArrayItem $arr 'password' $(if ($null -eq $d.password) { $null } else { To-PhpBytes ([string]$d.password) }) $false
                    Set-PhpArrayItem $arr 'host' $(if ($null -eq $d.ascii_host) { $null } else { To-PhpBytes ([string]$d.ascii_host) }) $false
                    Set-PhpArrayItem $arr 'port' $(if ($null -eq $d.port) { $null } else { [long]$d.port }) $false
                    Set-PhpArrayItem $arr 'path' (To-PhpBytes ([string]$d.path)) $false
                    Set-PhpArrayItem $arr 'query' $(if ($null -eq $d.query) { $null } else { To-PhpBytes ([string]$d.query) }) $false
                    Set-PhpArrayItem $arr 'fragment' $(if ($null -eq $d.fragment) { $null } else { To-PhpBytes ([string]$d.fragment) }) $false
                    return $arr
                }
                { $_ -in @('XMLWriter::toUri','XMLWriter::toMemory','XMLWriter::toStream') } {
                    $sArgs = if ($evalArgs.Count -gt 1) { $evalArgs.GetRange(1, $evalArgs.Count - 1).ToArray() } else { @() }
                    return (Invoke-PhpXmlWriterOp $op $null $sArgs)
                }
                { $_ -like 'XMLWriter::*' } {
                    $mArgs = if ($evalArgs.Count -gt 2) { $evalArgs.GetRange(2, $evalArgs.Count - 2).ToArray() } else { @() }
                    return (Invoke-PhpXmlWriterOp $op $self $mArgs)
                }
                { $_ -in @('XMLReader::open','XMLReader::XML','XMLReader::fromUri','XMLReader::fromString','XMLReader::fromStream') } {
                    $sArgs = if ($evalArgs.Count -gt 1) { $evalArgs.GetRange(1, $evalArgs.Count - 1).ToArray() } else { @() }
                    return (Invoke-PhpXmlReaderOp $op $null $sArgs)
                }
                { $_ -like 'XMLReader::*' } {
                    $mArgs = if ($evalArgs.Count -gt 2) { $evalArgs.GetRange(2, $evalArgs.Count - 2).ToArray() } else { @() }
                    return (Invoke-PhpXmlReaderOp $op $self $mArgs)
                }
                'XMLParser::__construct' {
                    Throw-PhpError 'Error' 'Cannot directly construct XMLParser, use xml_parser_create() or xml_parser_create_ns() instead'
                }
                'XMLParser::__clone' {
                    Throw-PhpError 'Error' 'Trying to clone an uncloneable object of class XMLParser'
                }
                'DeflateContext::__construct' {
                    Throw-PhpError 'Error' 'Cannot directly construct DeflateContext, use deflate_init() instead'
                }
                'DeflateContext::__clone' {
                    Throw-PhpError 'Error' 'Trying to clone an uncloneable object of class DeflateContext'
                }
                'InflateContext::__construct' {
                    Throw-PhpError 'Error' 'Cannot directly construct InflateContext, use inflate_init() instead'
                }
                'InflateContext::__clone' {
                    Throw-PhpError 'Error' 'Trying to clone an uncloneable object of class InflateContext'
                }
                'BcMath\Number::__construct' {
                    if ($self.Props.ContainsKey('value') -and -not $self.UnsetProps.Contains('value')) {
                        Throw-PhpError 'Error' 'Cannot modify readonly property BcMath\Number::$value'
                    }
                    $rawTxt = Resolve-PhpBcMathText $evalArgs[2]
                    $bcRes = [AllPhp.BcMathRuntime.PhpBcMathOps]::NormalizeForNumber($rawTxt, 'BcMath\Number::__construct', 1, 'num')
                    if ($null -ne $bcRes.ErrorType) { Throw-PhpError $bcRes.ErrorType $bcRes.ErrorMessage }
                    $self.Props['value'] = To-PhpBytes $bcRes.Value
                    $self.Props['scale'] = [long]$bcRes.Scale
                    [void]$self.UnsetProps.Remove('value')
                    [void]$self.UnsetProps.Remove('scale')
                    return $null
                }
                'BcMath\Number::add' {
                    $s1 = Get-PhpBcMathObjectText $self
                    $s2 = Resolve-PhpBcMathText $evalArgs[2]
                    $hasSc = ($evalArgs.Count -ge 4 -and $null -ne $evalArgs[3])
                    $scL = if ($hasSc) { [long]$evalArgs[3] } else { [long]0 }
                    if ($hasSc -and ($scL -lt 0 -or $scL -gt 2147483647)) {
                        Throw-PhpError 'ValueError' 'BcMath\Number::add(): Argument #2 ($scale) must be between 0 and 2147483647'
                    }
                    $bcRes = [AllPhp.BcMathRuntime.PhpBcMathOps]::Add($s1, $s2, $hasSc, [int]$scL, 'BcMath\Number::add', 'num', 'num', $null, 'BcMath\Number::add(): Argument #1 ($num) is not well-formed')
                    return (Complete-PhpBcMathResult $bcRes $true)
                }
                'BcMath\Number::sub' {
                    $s1 = Get-PhpBcMathObjectText $self
                    $s2 = Resolve-PhpBcMathText $evalArgs[2]
                    $hasSc = ($evalArgs.Count -ge 4 -and $null -ne $evalArgs[3])
                    $scL = if ($hasSc) { [long]$evalArgs[3] } else { [long]0 }
                    if ($hasSc -and ($scL -lt 0 -or $scL -gt 2147483647)) {
                        Throw-PhpError 'ValueError' 'BcMath\Number::sub(): Argument #2 ($scale) must be between 0 and 2147483647'
                    }
                    $bcRes = [AllPhp.BcMathRuntime.PhpBcMathOps]::Sub($s1, $s2, $hasSc, [int]$scL, 'BcMath\Number::sub', 'num', 'num', $null, 'BcMath\Number::sub(): Argument #1 ($num) is not well-formed')
                    return (Complete-PhpBcMathResult $bcRes $true)
                }
                'BcMath\Number::mul' {
                    $s1 = Get-PhpBcMathObjectText $self
                    $s2 = Resolve-PhpBcMathText $evalArgs[2]
                    $hasSc = ($evalArgs.Count -ge 4 -and $null -ne $evalArgs[3])
                    $scL = if ($hasSc) { [long]$evalArgs[3] } else { [long]0 }
                    if ($hasSc -and ($scL -lt 0 -or $scL -gt 2147483647)) {
                        Throw-PhpError 'ValueError' 'BcMath\Number::mul(): Argument #2 ($scale) must be between 0 and 2147483647'
                    }
                    $bcRes = [AllPhp.BcMathRuntime.PhpBcMathOps]::Mul($s1, $s2, $hasSc, [int]$scL, 'BcMath\Number::mul', 'num', 'num', $null, 'BcMath\Number::mul(): Argument #1 ($num) is not well-formed')
                    return (Complete-PhpBcMathResult $bcRes $true)
                }
                'BcMath\Number::div' {
                    $s1 = Get-PhpBcMathObjectText $self
                    $s2 = Resolve-PhpBcMathText $evalArgs[2]
                    $hasSc = ($evalArgs.Count -ge 4 -and $null -ne $evalArgs[3])
                    $scL = if ($hasSc) { [long]$evalArgs[3] } else { [long]0 }
                    if ($hasSc -and ($scL -lt 0 -or $scL -gt 2147483647)) {
                        Throw-PhpError 'ValueError' 'BcMath\Number::div(): Argument #2 ($scale) must be between 0 and 2147483647'
                    }
                    $bcRes = [AllPhp.BcMathRuntime.PhpBcMathOps]::Div($s1, $s2, $hasSc, [int]$scL, (-not $hasSc), 'BcMath\Number::div', 'num', 'num', $null, 'BcMath\Number::div(): Argument #1 ($num) is not well-formed')
                    return (Complete-PhpBcMathResult $bcRes $true)
                }
                'BcMath\Number::mod' {
                    $s1 = Get-PhpBcMathObjectText $self
                    $s2 = Resolve-PhpBcMathText $evalArgs[2]
                    $hasSc = ($evalArgs.Count -ge 4 -and $null -ne $evalArgs[3])
                    $scL = if ($hasSc) { [long]$evalArgs[3] } else { [long]0 }
                    if ($hasSc -and ($scL -lt 0 -or $scL -gt 2147483647)) {
                        Throw-PhpError 'ValueError' 'BcMath\Number::mod(): Argument #2 ($scale) must be between 0 and 2147483647'
                    }
                    $bcRes = [AllPhp.BcMathRuntime.PhpBcMathOps]::Mod($s1, $s2, $hasSc, [int]$scL, (-not $hasSc), 'BcMath\Number::mod', 'num', 'num', $null, 'BcMath\Number::mod(): Argument #1 ($num) is not well-formed')
                    return (Complete-PhpBcMathResult $bcRes $true)
                }
                'BcMath\Number::divmod' {
                    $s1 = Get-PhpBcMathObjectText $self
                    $s2 = Resolve-PhpBcMathText $evalArgs[2]
                    $hasSc = ($evalArgs.Count -ge 4 -and $null -ne $evalArgs[3])
                    $scL = if ($hasSc) { [long]$evalArgs[3] } else { [long]0 }
                    if ($hasSc -and ($scL -lt 0 -or $scL -gt 2147483647)) {
                        Throw-PhpError 'ValueError' 'BcMath\Number::divmod(): Argument #2 ($scale) must be between 0 and 2147483647'
                    }
                    $bcRes = [AllPhp.BcMathRuntime.PhpBcMathOps]::DivMod($s1, $s2, $hasSc, [int]$scL, (-not $hasSc), 'BcMath\Number::divmod', 'num', 'num', 'BcMath\Number::divmod(): Argument #1 ($num) is not well-formed')
                    if ($null -ne $bcRes.ErrorType) { Throw-PhpError $bcRes.ErrorType $bcRes.ErrorMessage }
                    $outArr = New-PhpArray
                    Set-PhpArrayItem $outArr $null (New-PhpBcMathNumberObject $bcRes.Quotient ([long]$bcRes.QuotientScale)) $true
                    Set-PhpArrayItem $outArr $null (New-PhpBcMathNumberObject $bcRes.Remainder ([long]$bcRes.RemainderScale)) $true
                    return $outArr
                }
                'BcMath\Number::powmod' {
                    $s1 = Get-PhpBcMathObjectText $self
                    $s2 = Resolve-PhpBcMathText $evalArgs[2]
                    $s3 = Resolve-PhpBcMathText $evalArgs[3]
                    $hasSc = ($evalArgs.Count -ge 5 -and $null -ne $evalArgs[4])
                    $scL = if ($hasSc) { [long]$evalArgs[4] } else { [long]0 }
                    if ($hasSc -and ($scL -lt 0 -or $scL -gt 2147483647)) {
                        Throw-PhpError 'ValueError' 'BcMath\Number::powmod(): Argument #3 ($scale) must be between 0 and 2147483647'
                    }
                    $bcRes = [AllPhp.BcMathRuntime.PhpBcMathOps]::PowMod($s1, $s2, $s3, $hasSc, [int]$scL, 'BcMath\Number::powmod', 'num', 'exponent', 'modulus')
                    return (Complete-PhpBcMathResult $bcRes $true)
                }
                'BcMath\Number::pow' {
                    $s1 = Get-PhpBcMathObjectText $self
                    $s2 = Resolve-PhpBcMathText $evalArgs[2]
                    $hasSc = ($evalArgs.Count -ge 4 -and $null -ne $evalArgs[3])
                    $scL = if ($hasSc) { [long]$evalArgs[3] } else { [long]0 }
                    if ($hasSc -and ($scL -lt 0 -or $scL -gt 2147483647)) {
                        Throw-PhpError 'ValueError' 'BcMath\Number::pow(): Argument #2 ($scale) must be between 0 and 2147483647'
                    }
                    $bcRes = [AllPhp.BcMathRuntime.PhpBcMathOps]::Pow($s1, $s2, $hasSc, [int]$scL, (-not $hasSc), $false, 'BcMath\Number::pow', 'exponent', 'exponent', $null, 'BcMath\Number::pow(): Argument #1 ($exponent) is not well-formed')
                    return (Complete-PhpBcMathResult $bcRes $true)
                }
                'BcMath\Number::sqrt' {
                    $s1 = Get-PhpBcMathObjectText $self
                    $hasSc = ($evalArgs.Count -ge 3 -and $null -ne $evalArgs[2])
                    $scL = if ($hasSc) { [long]$evalArgs[2] } else { [long]0 }
                    if ($hasSc -and ($scL -lt 0 -or $scL -gt 2147483647)) {
                        Throw-PhpError 'ValueError' 'BcMath\Number::sqrt(): Argument #1 ($scale) must be between 0 and 2147483647'
                    }
                    $bcRes = [AllPhp.BcMathRuntime.PhpBcMathOps]::Sqrt($s1, $hasSc, [int]$scL, (-not $hasSc), 'BcMath\Number::sqrt', 'num')
                    return (Complete-PhpBcMathResult $bcRes $true)
                }
                'BcMath\Number::floor' {
                    $s1 = Get-PhpBcMathObjectText $self
                    $bcRes = [AllPhp.BcMathRuntime.PhpBcMathOps]::Floor($s1, 'BcMath\Number::floor')
                    return (Complete-PhpBcMathResult $bcRes $true)
                }
                'BcMath\Number::ceil' {
                    $s1 = Get-PhpBcMathObjectText $self
                    $bcRes = [AllPhp.BcMathRuntime.PhpBcMathOps]::Ceil($s1, 'BcMath\Number::ceil')
                    return (Complete-PhpBcMathResult $bcRes $true)
                }
                'BcMath\Number::round' {
                    $s1 = Get-PhpBcMathObjectText $self
                    $prec = if ($evalArgs.Count -ge 3) { [long]$evalArgs[2] } else { [long]0 }
                    $modeInt = if ($evalArgs.Count -ge 4) { Resolve-PhpBcMathRoundingModeInt $evalArgs[3] } else { 0 }
                    $bcRes = [AllPhp.BcMathRuntime.PhpBcMathOps]::Round($s1, $prec, $modeInt, 'BcMath\Number::round')
                    return (Complete-PhpBcMathResult $bcRes $true)
                }
                'BcMath\Number::compare' {
                    $s1 = Get-PhpBcMathObjectText $self
                    $s2 = Resolve-PhpBcMathText $evalArgs[2]
                    $hasSc = ($evalArgs.Count -ge 4 -and $null -ne $evalArgs[3])
                    $scL = if ($hasSc) { [long]$evalArgs[3] } else { [long]0 }
                    if ($hasSc -and ($scL -lt 0 -or $scL -gt 2147483647)) {
                        Throw-PhpError 'ValueError' 'BcMath\Number::compare(): Argument #2 ($scale) must be between 0 and 2147483647'
                    }
                    $bcRes = [AllPhp.BcMathRuntime.PhpBcMathOps]::Comp($s1, $s2, $hasSc, [int]$scL, 'BcMath\Number::compare', 'num', 'num', 'BcMath\Number::compare(): Argument #1 ($num) is not well-formed')
                    if ($null -ne $bcRes.ErrorType) { Throw-PhpError $bcRes.ErrorType $bcRes.ErrorMessage }
                    return [long]$bcRes.Compare
                }
                'BcMath\Number::__toString' {
                    return (To-PhpBytes (Get-PhpBcMathObjectText $self))
                }
                'BcMath\Number::__serialize' {
                    $arr = New-PhpArray
                    Set-PhpArrayItem $arr 'value' (To-PhpBytes (Get-PhpBcMathObjectText $self)) $false
                    return $arr
                }
                'BcMath\Number::__unserialize' {
                    if ($self.Props.ContainsKey('value') -and -not $self.UnsetProps.Contains('value')) {
                        Throw-PhpError 'Error' 'Cannot modify readonly property BcMath\Number::$value'
                    }
                    $dataArr = $evalArgs[2]
                    $valKey = [AllPhp.ByteValues.PhpKey]::FromString((To-PhpBytes 'value'))
                    if (-not (Is-PhpArray $dataArr) -or $dataArr.Items.Count -ne 1 -or -not $dataArr.Items.Contains($valKey)) {
                        Throw-PhpError 'Exception' 'Invalid serialization data for BcMath\Number object'
                    }
                    $rawValItem = $dataArr.Items[$valKey]
                    if (Is-PhpRefCell $rawValItem) { $rawValItem = $rawValItem.Value }
                    if (-not (Is-PhpStringValue $rawValItem)) {
                        Throw-PhpError 'Exception' 'Invalid serialization data for BcMath\Number object'
                    }
                    $rawTxt = Get-PhpHostText $rawValItem
                    $parsed = [AllPhp.BcMathRuntime.PhpBcMathOps]::ParseNumber($rawTxt)
                    if ($rawTxt.Length -eq 0 -or -not $parsed.IsValid) {
                        Throw-PhpError 'Exception' 'Invalid serialization data for BcMath\Number object'
                    }
                    $norm = [AllPhp.BcMathRuntime.PhpBcMathOps]::NormalizeForNumber($rawTxt, 'BcMath\Number::__unserialize', 1, 'data')
                    if ($null -ne $norm.ErrorType) {
                        Throw-PhpError 'Exception' 'Invalid serialization data for BcMath\Number object'
                    }
                    $self.Props['value'] = To-PhpBytes $norm.Value
                    $self.Props['scale'] = [long]$norm.Scale
                    [void]$self.UnsetProps.Remove('value')
                    [void]$self.UnsetProps.Remove('scale')
                    return $null
                }
                'GMP::__construct' {
                    $numArg = if ($evalArgs.Count -ge 3) { $evalArgs[2] } else { [long]0 }
                    $baseArg = if ($evalArgs.Count -ge 4 -and $null -ne $evalArgs[3]) { [long]$evalArgs[3] } else { [long]0 }
                    if ($baseArg -ne 0 -and ($baseArg -lt 2 -or $baseArg -gt 62)) {
                        Throw-PhpError 'ValueError' 'GMP::__construct(): Argument #2 ($base) must be 0 or between 2 and 62'
                    }
                    if (Test-PhpGmpObject $numArg) {
                        Throw-PhpError 'TypeError' 'GMP::__construct(): Argument #1 ($num) must be of type string|int, GMP given'
                    }
                    $bi = Resolve-PhpGmpOperand $numArg 'GMP::__construct' 1 'num' $false ([int]$baseArg)
                    $self | Add-Member -NotePropertyName GmpValue -NotePropertyValue ([AllPhp.GmpRuntime.PhpGmpValue]::new($bi)) -Force
                    return $null
                }
                'GMP::__serialize' {
                    $arr = New-PhpArray
                    $hexStr = [AllPhp.GmpRuntime.PhpGmpOps]::ToBaseString((Get-PhpGmpBigInt $self), 16)
                    Set-PhpArrayItem $arr ([long]0) (To-PhpBytes $hexStr) $false
                    if ($self.Props.Count -gt 0) {
                        $dynArr = New-PhpArray
                        foreach ($dk in $self.Props.Keys) {
                            $dv = $self.Props[$dk]
                            Set-PhpArrayItem $dynArr $dk $dv (Is-PhpRefCell $dv)
                        }
                        Set-PhpArrayItem $arr ([long]1) $dynArr $false
                    }
                    return $arr
                }
                'GMP::__unserialize' {
                    $dataArr = $evalArgs[2]
                    if (-not (Is-PhpArray $dataArr) -or $dataArr.Items.Count -eq 0) {
                        Throw-PhpError 'Exception' 'Could not unserialize number'
                    }
                    $k0 = New-PhpIntegerKey ([long]0)
                    if (-not $dataArr.Items.Contains($k0)) {
                        Throw-PhpError 'Exception' 'Could not unserialize number'
                    }
                    $numVal = $dataArr.Items[$k0]; if (Is-PhpRefCell $numVal) { $numVal = $numVal.Value }
                    $k1 = New-PhpIntegerKey ([long]1)
                    $propsVal = $null
                    if ($dataArr.Items.Contains($k1)) {
                        $propsVal = $dataArr.Items[$k1]; if (Is-PhpRefCell $propsVal) { $propsVal = $propsVal.Value }
                    } elseif ($dataArr.Items.Count -gt 1) {
                        Throw-PhpError 'Exception' 'Could not unserialize properties'
                    }
                    Invoke-PhpGmpUnserializeState $self $numVal $propsVal 16
                    return $null
                }
                { $_ -is [string] -and $_.StartsWith('ZipArchive::', [System.StringComparison]::Ordinal) } {
                    return (Invoke-PhpZipArchiveOp $op $evalArgs)
                }
                { $_ -is [string] -and ($_.StartsWith('SimpleXMLElement::', [System.StringComparison]::Ordinal) -or $_.StartsWith('SimpleXMLIterator::', [System.StringComparison]::Ordinal)) } {
                    return (Invoke-PhpSimpleXmlOp $op $evalArgs)
                }
                { $_ -is [string] -and ($_.StartsWith('SQLite3::', [System.StringComparison]::Ordinal) -or $_.StartsWith('SQLite3Stmt::', [System.StringComparison]::Ordinal) -or $_.StartsWith('SQLite3Result::', [System.StringComparison]::Ordinal)) } {
                    return (Invoke-PhpSqlite3Op $op $evalArgs)
                }
                { $_ -is [string] -and ($_.StartsWith('PDO::', [System.StringComparison]::Ordinal) -or $_.StartsWith('PDORow::', [System.StringComparison]::Ordinal) -or $_.StartsWith('PDOStatement::', [System.StringComparison]::Ordinal) -or $_.StartsWith('PDOStatementIterator::', [System.StringComparison]::Ordinal) -or $_.StartsWith('Pdo\Sqlite::', [System.StringComparison]::Ordinal)) } {
                    return (Invoke-PhpPdoOp $op $evalArgs)
                }
                'Fiber::__construct' {
                    if ($self.PSObject.Properties['FiberState'] -and $null -ne $self.FiberState) {
                        Throw-PhpError 'FiberError' 'Cannot call constructor twice'
                    }
                    $cb = $evalArgs[2]
                    $fs = [pscustomobject]@{
                        Callback = $cb
                        Started = $false
                        Running = $false
                        Suspended = $false
                        Terminated = $false
                        ForceClosing = $false
                        HasReturn = $false
                        ReturnValue = $null
                        Threw = $false
                        BailedOut = $false
                        StartArgs = $null
                        Channel = $null
                        PowerShell = $null
                        AsyncResult = $null
                        Runspace = $null
                        FiberContext = $null
                        CallerContext = $null
                        OwnCallStack = @()
                        CallerStackBase = 0
                        StackSize = [long]0
                    }
                    $self | Add-Member -NotePropertyName FiberState -NotePropertyValue $fs -Force
                    [void]$state.ActiveFibers.Add($self)
                    [void]$state.LiveObjects.Add($self)
                    $state['HasDestructibleTracked'] = $true
                    Add-PhpGcPossibleRoot $cb
                    return $null
                }
                'Fiber::start' {
                    if ([bool]$state['InTickFunction']) {
                        Throw-PhpError 'FiberError' 'Cannot switch fibers in current execution context'
                    }
                    $fs = if ($self.PSObject.Properties['FiberState']) { $self.FiberState } else { $null }
                    if ($null -eq $fs -or [bool]$fs.Started) {
                        Throw-PhpError 'FiberError' 'Cannot start a fiber that has already been started'
                    }
                    $stackSize = [long]65536
                    if ($state.Ini.ContainsKey('fiber.stack_size')) {
                        $stackSize = Parse-PhpQuantity ([string]$state.Ini['fiber.stack_size'])
                    }
                    if ($stackSize -lt 8192) {
                        Throw-PhpError 'Exception' 'Fiber stack size is too small, it needs to be at least 8192 bytes'
                    }
                    $rawStartArgs = $evalArgs[2]
                    $startArgList = [System.Collections.Generic.List[object]]::new()
                    if (Is-PhpArray $rawStartArgs) {
                        foreach ($ak in $rawStartArgs.Items.Keys) {
                            [void]$startArgList.Add($rawStartArgs.Items[$ak])
                        }
                    }
                    Add-PhpMemoryAllocation $stackSize
                    $fs.StackSize = $stackSize
                    $fs.Channel = [AllPhp.FiberRuntime.FiberChannelV2]::new()
                    $fs.Runspace = Get-PhpFiberRunspace
                    $ps = [System.Management.Automation.PowerShell]::Create()
                    $ps.Runspace = $fs.Runspace
                    [void]$ps.AddScript({
                        param($fiberObj, $fsObj, $chObj)
                        try {
                            $chObj.WaitForCaller()
                            $argsArr = @()
                            if ($null -ne $fsObj.StartArgs) { $argsArr = @($fsObj.StartArgs) }
                            $fsObj.StartArgs = $null
                            $state.NextCallbackInternalFrame = $true
                            $retVal = Invoke-PhpValueCallable $fsObj.Callback $argsArr '' (New-PhpInternalCallPolicy)
                            if (Is-PhpRefCell $retVal) { $retVal = $retVal.Value }
                            $fsObj.ReturnValue = Copy-PhpValue $retVal
                            $fsObj.HasReturn = $true
                            $fsObj.Terminated = $true
                            $fsObj.Running = $false
                            $fsObj.Suspended = $false
                            $oldCb = $fsObj.Callback
                            $fsObj.Callback = $null
                            $fsObj.FiberContext = $null
                            Add-PhpGcRootReleaseCount $oldCb
                            $oldCb = $null
                            if ([bool]$state.GcEnabled -and [long]$state['GcRootBufferCount'] -ge 10000) {
                                $state['GcRootBufferCount'] = [long]0
                                Reclaim-PhpUnreachableObjects $fsObj.ReturnValue $null $true $false $false
                                $state.GcCollected += [long]$state['LastGcCollected']
                                $state.GcRuns++
                            }
                            $chObj.Action = 'returned'
                            $chObj.Value = $null
                        } catch {
                            $fsObj.StartArgs = $null
                            $fsObj.Terminated = $true
                            $fsObj.Running = $false
                            $fsObj.Suspended = $false
                            $fsObj.Callback = $null
                            $fsObj.FiberContext = $null
                            if (Test-PhpFiberForceClose $_) {
                                $fsObj.BailedOut = $true
                                $chObj.Action = 'force_closed'
                            } elseif ($isCli -and (Test-PhpCliExit $_)) {
                                $fsObj.BailedOut = $true
                                $chObj.Action = 'cli_exit'
                                $chObj.RawError = $_
                            } else {
                                $thrownEx = Get-PhpThrown $_
                                if ($null -ne $thrownEx) {
                                    Remove-PhpCaughtThrown $_
                                    $fsObj.Threw = $true
                                    $chObj.Action = 'threw'
                                    $chObj.Thrown = $thrownEx
                                    $chObj.RawError = $_
                                } else {
                                    $fsObj.BailedOut = $true
                                    $chObj.Action = 'host_error'
                                    $chObj.RawError = $_
                                }
                            }
                        } finally {
                            $chObj.SignalCaller()
                        }
                    }).AddArgument($self).AddArgument($fs).AddArgument($fs.Channel)
                    $fs.PowerShell = $ps
                    $fs.AsyncResult = $ps.BeginInvoke()
                    return (Switch-PhpToFiber $self 'start' $null $null $startArgList.ToArray())
                }
                'Fiber::resume' {
                    if ([bool]$state['InTickFunction']) {
                        Throw-PhpError 'FiberError' 'Cannot switch fibers in current execution context'
                    }
                    $fs = if ($self.PSObject.Properties['FiberState']) { $self.FiberState } else { $null }
                    if ($null -eq $fs -or -not [bool]$fs.Suspended -or [bool]$fs.Running) {
                        Throw-PhpError 'FiberError' 'Cannot resume a fiber that is not suspended'
                    }
                    $val = if ($evalArgs.Count -ge 3) { $evalArgs[2] } else { $null }
                    return (Switch-PhpToFiber $self 'resume' $val $null)
                }
                'Fiber::throw' {
                    if ([bool]$state['InTickFunction']) {
                        Throw-PhpError 'FiberError' 'Cannot switch fibers in current execution context'
                    }
                    $fs = if ($self.PSObject.Properties['FiberState']) { $self.FiberState } else { $null }
                    if ($null -eq $fs -or -not [bool]$fs.Suspended -or [bool]$fs.Running) {
                        Throw-PhpError 'FiberError' 'Cannot resume a fiber that is not suspended'
                    }
                    $exc = $evalArgs[2]
                    return (Switch-PhpToFiber $self 'throw' $null $exc)
                }
                'Fiber::suspend' {
                    if ([bool]$state['InTickFunction']) {
                        Throw-PhpError 'FiberError' 'Cannot switch fibers in current execution context'
                    }
                    if ([long]$state.GeneratorReplayMute -gt 0 -and $null -ne $state.ActiveGenerator) {
                        $actGen = $state.ActiveGenerator
                        $fIdx = [long]$actGen.FiberSuspendIndex
                        $actGen.FiberSuspendIndex = $fIdx + 1
                        if ($actGen.State.FiberSuspendResults.ContainsKey($fIdx)) {
                            return (Copy-PhpValue $actGen.State.FiberSuspendResults[$fIdx])
                        }
                        return $null
                    }
                    $curFiber = $state.ActiveFiber
                    if ($null -eq $curFiber -or -not ($curFiber.PSObject.Properties['FiberState'])) {
                        Throw-PhpError 'FiberError' 'Cannot suspend outside of a fiber'
                    }
                    $fs = $curFiber.FiberState
                    if ([bool]$fs.ForceClosing) {
                        Throw-PhpError 'FiberError' 'Cannot suspend in a force-closed fiber'
                    }
                    $val = if ($evalArgs.Count -ge 2) { $evalArgs[1] } else { $null }
                    $ownStack = [System.Collections.Generic.List[object]]::new()
                    for ($si = $fs.CallerStackBase; $si -lt $state.CallStack.Count; $si++) {
                        [void]$ownStack.Add($state.CallStack[$si])
                    }
                    $fs.OwnCallStack = $ownStack.ToArray()
                    $fs.FiberContext = Save-PhpExecutionContext $false
                    $fs.Running = $false
                    $fs.Suspended = $true
                    $ch = $fs.Channel
                    $ch.Action = 'suspended'
                    $ch.Value = $val
                    $ch.SignalCaller()
                    $ch.WaitForCaller()
                    if ($ch.Action -ceq 'force_close') {
                        $fs.ForceClosing = $true
                        $fcSig = [System.Exception]::new('ALL PHP: fiber force-close unwind')
                        $fcSig.Data['AllPhpFiberForceClose'] = $fiberForceCloseToken
                        throw $fcSig
                    }
                    if ($ch.Action -ceq 'throw') {
                        Throw-PhpObject $ch.Thrown
                    }
                    if ($null -ne $state.ActiveGenerator) {
                        $actGen = $state.ActiveGenerator
                        $fIdx = [long]$actGen.FiberSuspendIndex
                        $actGen.FiberSuspendIndex = $fIdx + 1
                        $actGen.State.FiberSuspendResults[$fIdx] = Copy-PhpValue $ch.Value
                    }
                    return $ch.Value
                }
                'Fiber::getCurrent' {
                    return $state.ActiveFiber
                }
                'Fiber::isStarted' {
                    $fs = if ($self.PSObject.Properties['FiberState']) { $self.FiberState } else { $null }
                    return ($null -ne $fs -and [bool]$fs.Started)
                }
                'Fiber::isSuspended' {
                    $fs = if ($self.PSObject.Properties['FiberState']) { $self.FiberState } else { $null }
                    return ($null -ne $fs -and [bool]$fs.Suspended)
                }
                'Fiber::isRunning' {
                    $fs = if ($self.PSObject.Properties['FiberState']) { $self.FiberState } else { $null }
                    return ($null -ne $fs -and [bool]$fs.Running)
                }
                'Fiber::isTerminated' {
                    $fs = if ($self.PSObject.Properties['FiberState']) { $self.FiberState } else { $null }
                    return ($null -ne $fs -and [bool]$fs.Terminated)
                }
                'Fiber::getReturn' {
                    $fs = if ($self.PSObject.Properties['FiberState']) { $self.FiberState } else { $null }
                    if ($null -eq $fs -or -not [bool]$fs.Started) {
                        Throw-PhpError 'FiberError' 'Cannot get fiber return value: The fiber has not been started'
                    }
                    if ([bool]$fs.Threw) {
                        Throw-PhpError 'FiberError' 'Cannot get fiber return value: The fiber threw an exception'
                    }
                    if ([bool]$fs.BailedOut) {
                        Throw-PhpError 'FiberError' 'Cannot get fiber return value: The fiber exited with a fatal error'
                    }
                    if (-not [bool]$fs.Terminated -or -not [bool]$fs.HasReturn) {
                        Throw-PhpError 'FiberError' 'Cannot get fiber return value: The fiber has not returned'
                    }
                    return $fs.ReturnValue
                }
                'Throwable::getTraceAsString' {
                    $traceArr = Get-PhpThrowablePrivateProp $self 'trace'
                    return (To-PhpBytes (Format-PhpTraceArrayToString $traceArr))
                }
                'MultipleIterator::__construct' {
                    $flags = if ($evalArgs.Count -ge 3) { [long]$evalArgs[2] } else { [long]1 }
                    $self | Add-Member -NotePropertyName MultiIterFlags -NotePropertyValue $flags -Force
                    $self | Add-Member -NotePropertyName MultiIterList -NotePropertyValue ([System.Collections.Generic.List[object]]::new()) -Force
                    return $null
                }
                'MultipleIterator::getFlags' {
                    return [long]$self.MultiIterFlags
                }
                'MultipleIterator::setFlags' {
                    $self.MultiIterFlags = [long]$evalArgs[2]
                    return $null
                }
                'MultipleIterator::attachIterator' {
                    $itObj = $evalArgs[2]
                    $infoVal = if ($evalArgs.Count -ge 4) { $evalArgs[3] } else { $null }
                    foreach ($entry in $self.MultiIterList) {
                        if ([object]::ReferenceEquals($entry.Iter, $itObj)) {
                            Throw-PhpError 'InvalidArgumentException' 'Iterator was already attached'
                        }
                    }
                    if ($null -ne $infoVal -and (([long]$self.MultiIterFlags -band 2) -ne 0)) {
                        foreach ($entry in $self.MultiIterList) {
                            if ($null -ne $entry.Info -and [string]$entry.Info -ceq [string]$infoVal) {
                                Throw-PhpError 'InvalidArgumentException' 'Key duplication error'
                            }
                        }
                    }
                    [void]$self.MultiIterList.Add([pscustomobject]@{ Iter=$itObj; Info=$infoVal })
                    return $null
                }
                'MultipleIterator::detachIterator' {
                    $itObj = $evalArgs[2]
                    for ($mi = $self.MultiIterList.Count - 1; $mi -ge 0; $mi--) {
                        if ([object]::ReferenceEquals($self.MultiIterList[$mi].Iter, $itObj)) {
                            $self.MultiIterList.RemoveAt($mi)
                            break
                        }
                    }
                    return $null
                }
                'MultipleIterator::containsIterator' {
                    $itObj = $evalArgs[2]
                    foreach ($entry in $self.MultiIterList) {
                        if ([object]::ReferenceEquals($entry.Iter, $itObj)) { return $true }
                    }
                    return $false
                }
                'MultipleIterator::countIterators' {
                    return [long]$self.MultiIterList.Count
                }
                'MultipleIterator::rewind' {
                    foreach ($entry in $self.MultiIterList) {
                        [void](Invoke-PhpMethod $entry.Iter 'rewind' @())
                    }
                    return $null
                }
                'MultipleIterator::valid' {
                    if ($self.MultiIterList.Count -eq 0) { return $false }
                    $needAll = (([long]$self.MultiIterFlags -band 1) -ne 0)
                    foreach ($entry in $self.MultiIterList) {
                        $isV = Is-Truthy (Invoke-PhpMethod $entry.Iter 'valid' @())
                        if ($needAll -and -not $isV) { return $false }
                        if (-not $needAll -and $isV) { return $true }
                    }
                    return $needAll
                }
                'MultipleIterator::current' {
                    $out = New-PhpArray
                    $isAssoc = (([long]$self.MultiIterFlags -band 2) -ne 0)
                    $needAll = (([long]$self.MultiIterFlags -band 1) -ne 0)
                    for ($mi = 0; $mi -lt $self.MultiIterList.Count; $mi++) {
                        $entry = $self.MultiIterList[$mi]
                        $isV = Is-Truthy (Invoke-PhpMethod $entry.Iter 'valid' @())
                        if (-not $isV -and $needAll) {
                            Throw-PhpError 'RuntimeException' 'Called current() with non valid sub iterator'
                        }
                        $val = if ($isV) { Invoke-PhpMethod $entry.Iter 'current' @() } else { $null }
                        $k = if ($isAssoc -and $null -ne $entry.Info) { $entry.Info } else { [long]$mi }
                        Set-PhpArrayItem $out $k $val $false
                    }
                    return $out
                }
                'MultipleIterator::key' {
                    $out = New-PhpArray
                    $isAssoc = (([long]$self.MultiIterFlags -band 2) -ne 0)
                    $needAll = (([long]$self.MultiIterFlags -band 1) -ne 0)
                    for ($mi = 0; $mi -lt $self.MultiIterList.Count; $mi++) {
                        $entry = $self.MultiIterList[$mi]
                        $isV = Is-Truthy (Invoke-PhpMethod $entry.Iter 'valid' @())
                        if (-not $isV -and $needAll) {
                            Throw-PhpError 'RuntimeException' 'Called key() with non valid sub iterator'
                        }
                        $kv = if ($isV) { Invoke-PhpMethod $entry.Iter 'key' @() } else { $null }
                        $k = if ($isAssoc -and $null -ne $entry.Info) { $entry.Info } else { [long]$mi }
                        Set-PhpArrayItem $out $k $kv $false
                    }
                    return $out
                }
                'MultipleIterator::next' {
                    foreach ($entry in $self.MultiIterList) {
                        [void](Invoke-PhpMethod $entry.Iter 'next' @())
                    }
                    return $null
                }
                'Directory::read' {
                    $h = if ($self.Props.ContainsKey('handle')) { $self.Props['handle'] } else { $null }
                    if ($null -eq $h -or -not ($h.PSObject.Properties['DirEntries']) -or $null -eq $h.DirEntries) {
                        return $false
                    }
                    if ($h.DirPos -ge $h.DirEntries.Count) { return $false }
                    $ent = [string]$h.DirEntries[$h.DirPos]
                    $h.DirPos = [long]$h.DirPos + 1
                    return (To-PhpBytes $ent)
                }
                'Directory::rewind' {
                    $h = if ($self.Props.ContainsKey('handle')) { $self.Props['handle'] } else { $null }
                    if ($null -ne $h -and $h.PSObject.Properties['DirEntries']) { $h.DirPos = [long]0 }
                    return $null
                }
                'Directory::close' {
                    $h = if ($self.Props.ContainsKey('handle')) { $self.Props['handle'] } else { $null }
                    if ($null -ne $h -and $h.PSObject.Properties['DirEntries']) { $h.DirEntries = $null; $h.DirClosed = $true }
                    return $null
                }
                'HashContext::__debugInfo' {
                    $hc = if ($self.PSObject.Properties['HashContextState']) { $self.HashContextState } else { $null }
                    $res = New-PhpArray
                    if ($null -ne $hc) {
                        Set-PhpArrayItem $res 'algo' (To-PhpBytes $hc.Algo) $false
                    }
                    return $res
                }
                'HashContext::__serialize' {
                    $hc = if ($self.PSObject.Properties['HashContextState']) { $self.HashContextState } else { $null }
                    if ($null -eq $hc -or $hc.IsFinalized) {
                        $algoNameDisp = if ($null -ne $hc) { $hc.Algo } else { '' }
                        Throw-PhpError 'Exception' ('HashContext for algorithm "' + $algoNameDisp + '" cannot be serialized')
                    }
                    if (($hc.Flags -band 1) -ne 0) {
                        Throw-PhpError 'Exception' 'HashContext with HASH_HMAC option cannot be serialized'
                    }
                    $stateItems = $hc.Inner.SerializeState()
                    if ($null -eq $stateItems) {
                        Throw-PhpError 'Exception' ('HashContext for algorithm "' + $hc.Algo + '" cannot be serialized')
                    }
                    $stateArr = New-PhpArray
                    foreach ($item in $stateItems) {
                        if ($item -is [byte[]]) {
                            Set-PhpArrayItem $stateArr $null ([AllPhp.ByteValues.PhpBytes]::FromBytes($item)) $true
                        } elseif ($item -is [string]) {
                            Set-PhpArrayItem $stateArr $null (To-PhpBytes $item) $true
                        } elseif ($item -is [uint32]) {
                            $sv = [int32][uint32]$item
                            Set-PhpArrayItem $stateArr $null ([long]$sv) $true
                        } elseif ($item -is [int] -or $item -is [long]) {
                            Set-PhpArrayItem $stateArr $null ([long]$item) $true
                        } else {
                            Set-PhpArrayItem $stateArr $null $item $true
                        }
                    }
                    $out = New-PhpArray
                    Set-PhpArrayItem $out $null (To-PhpBytes $hc.Inner.SerializeAlgoName) $true
                    Set-PhpArrayItem $out $null ([long]$hc.Flags) $true
                    Set-PhpArrayItem $out $null $stateArr $true
                    Set-PhpArrayItem $out $null ([long]$hc.Inner.SerializeMagic()) $true
                    Set-PhpArrayItem $out $null (New-PhpArray) $true
                    return $out
                }
                'HashContext::__unserialize' {
                    if ($self.PSObject.Properties['HashContextState'] -and $null -ne $self.HashContextState) {
                        Throw-PhpError 'Exception' 'HashContext::__unserialize called on initialized object'
                    }
                    $dataArr = if ($evalArgs.Count -ge 3) { $evalArgs[2] } else { $null }
                    if ($null -eq $dataArr -or -not (Is-PhpArray $dataArr) -or $dataArr.Items.Count -ne 5) {
                        Throw-PhpError 'Exception' 'Incomplete or ill-formed serialization data'
                    }
                    $k0 = New-PhpIntegerKey 0; $k1 = New-PhpIntegerKey 1; $k2 = New-PhpIntegerKey 2; $k3 = New-PhpIntegerKey 3; $k4 = New-PhpIntegerKey 4
                    if (-not ($dataArr.Items.Contains($k0) -and $dataArr.Items.Contains($k1) -and $dataArr.Items.Contains($k2) -and $dataArr.Items.Contains($k3) -and $dataArr.Items.Contains($k4))) {
                        Throw-PhpError 'Exception' 'Incomplete or ill-formed serialization data'
                    }
                    $vAlgo = $dataArr.Items[$k0]; $vFlags = $dataArr.Items[$k1]; $vState = $dataArr.Items[$k2]; $vMagic = $dataArr.Items[$k3]; $vOpts = $dataArr.Items[$k4]
                    if (-not (Is-PhpStringValue $vAlgo) -or -not ($vFlags -is [long] -or $vFlags -is [int])) {
                        Throw-PhpError 'Exception' 'Incomplete or ill-formed serialization data'
                    }
                    $flagsVal = [long]$vFlags
                    if (($flagsVal -band 1) -ne 0) {
                        Throw-PhpError 'Exception' 'HashContext with HASH_HMAC option cannot be serialized'
                    }
                    if ($flagsVal -ne 0 -and $flagsVal -ne 2) {
                        Throw-PhpError 'Exception' 'Incomplete or ill-formed serialization data'
                    }
                    $algoStr = [AllPhp.HashRuntime.HashEngine]::NormalizeAlgo((Get-PhpHostText (To-PhpBytes $vAlgo)))
                    if (-not [AllPhp.HashRuntime.HashEngine]::IsValidAlgo($algoStr)) {
                        Throw-PhpError 'Exception' 'Unknown hash algorithm'
                    }
                    if (-not (Is-PhpArray $vState) -or -not ($vMagic -is [long] -or $vMagic -is [int]) -or -not (Is-PhpArray $vOpts)) {
                        Throw-PhpError 'Exception' ('Incomplete or ill-formed serialization data ("' + $algoStr + '" code -1)')
                    }
                    $ctxState = [AllPhp.HashRuntime.HashEngine]::CreateContext($algoStr, 0, $null, $false, [uint64]0, $null)
                    if ($null -eq $ctxState.Inner.SerializeState()) {
                        Throw-PhpError 'Exception' ('HashContext for algorithm "' + $algoStr + '" cannot be serialized')
                    }
                    $expectedMagic = $ctxState.Inner.SerializeMagic()
                    if ([int]$vMagic -ne $expectedMagic) {
                        Throw-PhpError 'Exception' ('Incomplete or ill-formed serialization data ("' + $algoStr + '" code -1)')
                    }
                    $sCnt = $vState.Items.Count
                    $csArr = [object[]]::new($sCnt)
                    for ($si = 0; $si -lt $sCnt; $si++) {
                        $sKey = New-PhpIntegerKey ([long]$si)
                        if (-not $vState.Items.Contains($sKey)) {
                            Throw-PhpError 'Exception' ('Incomplete or ill-formed serialization data ("' + $algoStr + '" code -1)')
                        }
                        $sv = $vState.Items[$sKey]
                        if ($sv -is [long] -or $sv -is [int]) {
                            $csArr[$si] = [long]$sv
                        } elseif (Is-PhpStringValue $sv) {
                            $csArr[$si] = (To-PhpBytes $sv).ToArray()
                        } else {
                            $csArr[$si] = $sv
                        }
                    }
                    $uRc = $ctxState.Inner.UnserializeState($csArr)
                    if ($uRc -ne 0) {
                        Throw-PhpError 'Exception' ('Incomplete or ill-formed serialization data ("' + $algoStr + '" code ' + $uRc + ')')
                    }
                    $self | Add-Member -NotePropertyName HashContextState -NotePropertyValue $ctxState -Force
                    return $null
                }
                'Random\Engine\Mt19937::__construct' {
                    $seedArg = if ($evalArgs.Count -ge 3) { $evalArgs[2] } else { $null }
                    $modeArg = if ($evalArgs.Count -ge 4 -and $null -ne $evalArgs[3]) { [long]$evalArgs[3] } else { [long]0 }
                    if ($modeArg -ne 0 -and $modeArg -ne 1) {
                        Throw-PhpError 'ValueError' 'Random\Engine\Mt19937::__construct(): Argument #2 ($mode) must be either MT_RAND_MT19937 or MT_RAND_PHP'
                    }
                    if ($modeArg -eq 1 -and ($isCli -or $PhpDiagnostics)) {
                        Write-PhpDiagnostic 8192 'The MT_RAND_PHP variant of Mt19937 is deprecated'
                    }
                    $mtEng = if ($null -eq $seedArg) {
                        [AllPhp.RandomRuntime.PhpMt19937Engine]::new([AllPhp.RandomRuntime.ByteHelpers]::GenerateCryptoSeed32(), [int]$modeArg)
                    } else {
                        [uint32]$uSeed = ([long]$seedArg -band 0xffffffffL)
                        [AllPhp.RandomRuntime.PhpMt19937Engine]::new($uSeed, [int]$modeArg)
                    }
                    $self | Add-Member -NotePropertyName RandomEngineState -NotePropertyValue $mtEng -Force
                    return $null
                }
                'Random\Engine\Mt19937::generate' {
                    $mtEng = $self.RandomEngineState
                    return [AllPhp.ByteValues.PhpBytes]::FromBytes($mtEng.Generate())
                }
                'Random\Engine\Mt19937::__serialize' {
                    $mtEng = $self.RandomEngineState
                    $stArr = ConvertTo-PhpHexStatesArray ($mtEng.SerializeHexStates()) $true $mtEng.Count $mtEng.Mode
                    $out = New-PhpArray
                    Set-PhpArrayItem $out $null (New-PhpArray) $true
                    Set-PhpArrayItem $out $null $stArr $true
                    return $out
                }
                'Random\Engine\Mt19937::__debugInfo' {
                    $mtEng = $self.RandomEngineState
                    $stArr = ConvertTo-PhpHexStatesArray ($mtEng.SerializeHexStates()) $true $mtEng.Count $mtEng.Mode
                    $out = New-PhpArray
                    Set-PhpArrayItem $out '__states' $stArr $false
                    return $out
                }
                'Random\Engine\Mt19937::__unserialize' {
                    $dataArr = if ($evalArgs.Count -ge 3) { $evalArgs[2] } else { $null }
                    $k0 = New-PhpIntegerKey 0; $k1 = New-PhpIntegerKey 1
                    $okMt = $false
                    $parsedMt = $null
                    if ((Is-PhpArray $dataArr) -and $dataArr.Items.Count -eq 2 -and $dataArr.Items.Contains($k0) -and $dataArr.Items.Contains($k1)) {
                        $d0 = $dataArr.Items[$k0]
                        $d1 = $dataArr.Items[$k1]
                        if ((Is-PhpArray $d0) -and $d0.Items.Count -eq 0 -and (Is-PhpArray $d1) -and $d1.Items.Count -eq 626) {
                            $hexArr = [string[]]::new(624)
                            $allStr = $true
                            for ($mi = 0; $mi -lt 624; $mi++) {
                                $mk = New-PhpIntegerKey ([long]$mi)
                                if (-not $d1.Items.Contains($mk)) { $allStr = $false; break }
                                $mv = $d1.Items[$mk]
                                if (-not (Is-PhpStringValue $mv)) { $allStr = $false; break }
                                $hexArr[$mi] = Get-PhpHostText (To-PhpBytes $mv)
                            }
                            $mkC = New-PhpIntegerKey 624; $mkM = New-PhpIntegerKey 625
                            if ($allStr -and $d1.Items.Contains($mkC) -and $d1.Items.Contains($mkM)) {
                                $cv = $d1.Items[$mkC]; $mv2 = $d1.Items[$mkM]
                                if (($cv -is [long] -or $cv -is [int]) -and ($mv2 -is [long] -or $mv2 -is [int])) {
                                    $cInt = [long]$cv; $mInt = [long]$mv2
                                    if ($cInt -ge 0 -and $cInt -le 624 -and ($mInt -eq 0 -or $mInt -eq 1)) {
                                        $okMt = [AllPhp.RandomRuntime.PhpMt19937Engine]::TryUnserialize($hexArr, [int]$cInt, [int]$mInt, [ref]$parsedMt)
                                    }
                                }
                            }
                        }
                    }
                    if (-not $okMt -or $null -eq $parsedMt) {
                        Throw-PhpError 'Exception' 'Invalid serialization data for Random\Engine\Mt19937 object'
                    }
                    $self | Add-Member -NotePropertyName RandomEngineState -NotePropertyValue $parsedMt -Force
                    return $null
                }
                'Random\Engine\PcgOneseq128XslRr64::__construct' {
                    $seedArg = if ($evalArgs.Count -ge 3) { $evalArgs[2] } else { $null }
                    $pcgEng = Invoke-PhpWithRandomExceptionBridge {
                        if ($null -eq $seedArg) {
                            return [AllPhp.RandomRuntime.PhpPcg128Engine]::new()
                        } elseif ($seedArg -is [long] -or $seedArg -is [int]) {
                            return [AllPhp.RandomRuntime.PhpPcg128Engine]::new([long]$seedArg)
                        } else {
                            $sb = (To-PhpBytes $seedArg).ToArray()
                            return [AllPhp.RandomRuntime.PhpPcg128Engine]::new([byte[]]$sb)
                        }
                    }
                    $self | Add-Member -NotePropertyName RandomEngineState -NotePropertyValue $pcgEng -Force
                    return $null
                }
                'Random\Engine\PcgOneseq128XslRr64::generate' {
                    $pcgEng = $self.RandomEngineState
                    return [AllPhp.ByteValues.PhpBytes]::FromBytes($pcgEng.Generate())
                }
                'Random\Engine\PcgOneseq128XslRr64::jump' {
                    $adv = [long]$evalArgs[2]
                    if ($adv -lt 0) {
                        Throw-PhpError 'ValueError' 'Random\Engine\PcgOneseq128XslRr64::jump(): Argument #1 ($advance) must be greater than or equal to 0'
                    }
                    $self.RandomEngineState.Jump([uint64]$adv)
                    return $null
                }
                'Random\Engine\PcgOneseq128XslRr64::__serialize' {
                    $pcgEng = $self.RandomEngineState
                    $stArr = ConvertTo-PhpHexStatesArray ($pcgEng.SerializeHexStates()) $false 0 0
                    $out = New-PhpArray
                    Set-PhpArrayItem $out $null (New-PhpArray) $true
                    Set-PhpArrayItem $out $null $stArr $true
                    return $out
                }
                'Random\Engine\PcgOneseq128XslRr64::__debugInfo' {
                    $pcgEng = $self.RandomEngineState
                    $stArr = ConvertTo-PhpHexStatesArray ($pcgEng.SerializeHexStates()) $false 0 0
                    $out = New-PhpArray
                    Set-PhpArrayItem $out '__states' $stArr $false
                    return $out
                }
                'Random\Engine\PcgOneseq128XslRr64::__unserialize' {
                    $dataArr = if ($evalArgs.Count -ge 3) { $evalArgs[2] } else { $null }
                    $k0 = New-PhpIntegerKey 0; $k1 = New-PhpIntegerKey 1
                    $okPcg = $false
                    $parsedPcg = $null
                    if ((Is-PhpArray $dataArr) -and $dataArr.Items.Count -eq 2 -and $dataArr.Items.Contains($k0) -and $dataArr.Items.Contains($k1)) {
                        $d0 = $dataArr.Items[$k0]
                        $d1 = $dataArr.Items[$k1]
                        if ((Is-PhpArray $d0) -and $d0.Items.Count -eq 0 -and (Is-PhpArray $d1) -and $d1.Items.Count -eq 2 -and $d1.Items.Contains($k0) -and $d1.Items.Contains($k1)) {
                            $v0 = $d1.Items[$k0]; $v1 = $d1.Items[$k1]
                            if ((Is-PhpStringValue $v0) -and (Is-PhpStringValue $v1)) {
                                $okPcg = [AllPhp.RandomRuntime.PhpPcg128Engine]::TryUnserialize((Get-PhpHostText (To-PhpBytes $v0)), (Get-PhpHostText (To-PhpBytes $v1)), [ref]$parsedPcg)
                            }
                        }
                    }
                    if (-not $okPcg -or $null -eq $parsedPcg) {
                        Throw-PhpError 'Exception' 'Invalid serialization data for Random\Engine\PcgOneseq128XslRr64 object'
                    }
                    $self | Add-Member -NotePropertyName RandomEngineState -NotePropertyValue $parsedPcg -Force
                    return $null
                }
                'Random\Engine\Xoshiro256StarStar::__construct' {
                    $seedArg = if ($evalArgs.Count -ge 3) { $evalArgs[2] } else { $null }
                    $xoEng = Invoke-PhpWithRandomExceptionBridge {
                        if ($null -eq $seedArg) {
                            return [AllPhp.RandomRuntime.PhpXoshiro256Engine]::new()
                        } elseif ($seedArg -is [long] -or $seedArg -is [int]) {
                            return [AllPhp.RandomRuntime.PhpXoshiro256Engine]::new([long]$seedArg)
                        } else {
                            $sb = (To-PhpBytes $seedArg).ToArray()
                            return [AllPhp.RandomRuntime.PhpXoshiro256Engine]::new([byte[]]$sb)
                        }
                    }
                    $self | Add-Member -NotePropertyName RandomEngineState -NotePropertyValue $xoEng -Force
                    return $null
                }
                'Random\Engine\Xoshiro256StarStar::generate' {
                    return [AllPhp.ByteValues.PhpBytes]::FromBytes($self.RandomEngineState.Generate())
                }
                'Random\Engine\Xoshiro256StarStar::jump' {
                    $self.RandomEngineState.Jump()
                    return $null
                }
                'Random\Engine\Xoshiro256StarStar::jumpLong' {
                    $self.RandomEngineState.JumpLong()
                    return $null
                }
                'Random\Engine\Xoshiro256StarStar::__serialize' {
                    $xoEng = $self.RandomEngineState
                    $stArr = ConvertTo-PhpHexStatesArray ($xoEng.SerializeHexStates()) $false 0 0
                    $out = New-PhpArray
                    Set-PhpArrayItem $out $null (New-PhpArray) $true
                    Set-PhpArrayItem $out $null $stArr $true
                    return $out
                }
                'Random\Engine\Xoshiro256StarStar::__debugInfo' {
                    $xoEng = $self.RandomEngineState
                    $stArr = ConvertTo-PhpHexStatesArray ($xoEng.SerializeHexStates()) $false 0 0
                    $out = New-PhpArray
                    Set-PhpArrayItem $out '__states' $stArr $false
                    return $out
                }
                'Random\Engine\Xoshiro256StarStar::__unserialize' {
                    $dataArr = if ($evalArgs.Count -ge 3) { $evalArgs[2] } else { $null }
                    $k0 = New-PhpIntegerKey 0; $k1 = New-PhpIntegerKey 1
                    $okXo = $false
                    $parsedXo = $null
                    if ((Is-PhpArray $dataArr) -and $dataArr.Items.Count -eq 2 -and $dataArr.Items.Contains($k0) -and $dataArr.Items.Contains($k1)) {
                        $d0 = $dataArr.Items[$k0]
                        $d1 = $dataArr.Items[$k1]
                        if ((Is-PhpArray $d0) -and $d0.Items.Count -eq 0 -and (Is-PhpArray $d1) -and $d1.Items.Count -eq 4) {
                            $hex4 = [string[]]::new(4)
                            $allStr = $true
                            for ($xi = 0; $xi -lt 4; $xi++) {
                                $xk = New-PhpIntegerKey ([long]$xi)
                                if (-not $d1.Items.Contains($xk)) { $allStr = $false; break }
                                $xv = $d1.Items[$xk]
                                if (-not (Is-PhpStringValue $xv)) { $allStr = $false; break }
                                $hex4[$xi] = Get-PhpHostText (To-PhpBytes $xv)
                            }
                            if ($allStr) {
                                $okXo = [AllPhp.RandomRuntime.PhpXoshiro256Engine]::TryUnserialize($hex4, [ref]$parsedXo)
                            }
                        }
                    }
                    if (-not $okXo -or $null -eq $parsedXo) {
                        Throw-PhpError 'Exception' 'Invalid serialization data for Random\Engine\Xoshiro256StarStar object'
                    }
                    $self | Add-Member -NotePropertyName RandomEngineState -NotePropertyValue $parsedXo -Force
                    return $null
                }
                'Random\Engine\Secure::generate' {
                    $secEng = Get-PhpNativeRandomEngine $self
                    return [AllPhp.ByteValues.PhpBytes]::FromBytes($secEng.Generate())
                }
                'Random\Randomizer::__serialize' {
                    $engVal = $self.Props['engine']
                    $inner = New-PhpArray
                    Set-PhpArrayItem $inner 'engine' $engVal $false
                    $out = New-PhpArray
                    Set-PhpArrayItem $out $null $inner $true
                    return $out
                }
                'Random\Randomizer::__unserialize' {
                    if ($self.Props.ContainsKey('engine')) {
                        Throw-PhpError 'Exception' 'Invalid serialization data for Random\Randomizer object'
                    }
                    $dataArr = if ($evalArgs.Count -ge 3) { $evalArgs[2] } else { $null }
                    $k0 = New-PhpIntegerKey 0
                    $kEng = To-PhpKey (To-PhpBytes 'engine') $false
                    $engCandidate = $null
                    $validRnd = $false
                    if ((Is-PhpArray $dataArr) -and $dataArr.Items.Count -eq 1 -and $dataArr.Items.Contains($k0)) {
                        $d0 = $dataArr.Items[$k0]
                        if ((Is-PhpArray $d0) -and $d0.Items.Count -eq 1 -and $d0.Items.Contains($kEng)) {
                            $engCandidate = $d0.Items[$kEng]
                            if (Is-PhpRefCell $engCandidate) { $engCandidate = $engCandidate.Value }
                            if ((Is-PhpObject $engCandidate) -and (Test-PhpInstanceOf $engCandidate.Class 'Random\Engine')) {
                                $validRnd = $true
                            }
                        }
                    }
                    if (-not $validRnd) {
                        Throw-PhpError 'Exception' 'Invalid serialization data for Random\Randomizer object'
                    }
                    $self.Props['engine'] = $engCandidate
                    if ($self.PSObject.Properties['UnsetProps'] -and $null -ne $self.UnsetProps) {
                        [void]$self.UnsetProps.Remove('engine')
                    }
                    return $null
                }
                'Random\Randomizer::nextInt' {
                    $engObj = $self.Props['engine']
                    $nat = Get-PhpNativeRandomEngine $engObj
                    if ($null -ne $nat) {
                        return [long]([AllPhp.RandomRuntime.PhpRandomOps]::NextInt($nat))
                    }
                    $chunk = Read-PhpUserRandomRawBytes $engObj
                    $len = [Math]::Min($chunk.Length, 8)
                    $buf8 = [byte[]]::new(8)
                    [System.Buffer]::BlockCopy($chunk, 0, $buf8, 0, $len)
                    [uint64]$raw = [AllPhp.RandomRuntime.ByteHelpers]::ReadUInt64LE($buf8, 0)
                    return [long]($raw -shr 1)
                }
                'Random\Randomizer::nextFloat' {
                    $engObj = $self.Props['engine']
                    $nat = Get-PhpNativeRandomEngine $engObj
                    if ($null -ne $nat) {
                        return [double]([AllPhp.RandomRuntime.PhpRandomOps]::NextFloat($nat))
                    }
                    [uint64]$u64 = Invoke-PhpUserRandomU64 $engObj
                    return [double]([double]($u64 -shr 11) * (1.0 / 9007199254740992.0))
                }
                'Random\Randomizer::getFloat' {
                    $engObj = $self.Props['engine']
                    $minV = [double]$evalArgs[2]
                    $maxV = [double]$evalArgs[3]
                    $bdObj = $evalArgs[4]
                    $bdInt = switch ($bdObj.EnumCase) {
                        'ClosedOpen' { 0 }
                        'ClosedClosed' { 1 }
                        'OpenClosed' { 2 }
                        'OpenOpen' { 3 }
                        default { 0 }
                    }
                    $nat = Get-PhpNativeRandomEngine $engObj
                    if ($null -ne $nat) {
                        return (Invoke-PhpWithRandomExceptionBridge {
                            return [double]([AllPhp.RandomRuntime.PhpRandomOps]::GetFloat($nat, $minV, $maxV, $bdInt))
                        })
                    }
                    $gParams = Invoke-PhpWithRandomExceptionBridge {
                        return [AllPhp.RandomRuntime.PhpRandomOps]::ComputeGammaSectionParams($minV, $maxV, $bdInt)
                    }
                    [uint64]$k = Invoke-PhpUserRange64 $engObj $gParams.Umax
                    return [double]([AllPhp.RandomRuntime.PhpRandomOps]::FinishGammaSection($gParams, $k))
                }
                'Random\Randomizer::getInt' {
                    $engObj = $self.Props['engine']
                    $minV = [long]$evalArgs[2]
                    $maxV = [long]$evalArgs[3]
                    if ($maxV -lt $minV) {
                        Throw-PhpError 'ValueError' 'Random\Randomizer::getInt(): Argument #2 ($max) must be greater than or equal to argument #1 ($min)'
                    }
                    $nat = Get-PhpNativeRandomEngine $engObj
                    if ($null -ne $nat) {
                        return (Invoke-PhpWithRandomExceptionBridge {
                            return [long]([AllPhp.RandomRuntime.PhpRandomOps]::RangeInt($nat, $minV, $maxV, $true))
                        })
                    }
                    return (Invoke-PhpUserRangeInt $engObj $minV $maxV)
                }
                'Random\Randomizer::getBytes' {
                    $engObj = $self.Props['engine']
                    $lenArg = [long]$evalArgs[2]
                    if ($lenArg -lt 1) {
                        Throw-PhpError 'ValueError' 'Random\Randomizer::getBytes(): Argument #1 ($length) must be greater than 0'
                    }
                    if ($lenArg -gt [int]::MaxValue) {
                        Throw-PhpError 'ValueError' 'Random\Randomizer::getBytes(): Argument #1 ($length) is too large'
                    }
                    $nat = Get-PhpNativeRandomEngine $engObj
                    if ($null -ne $nat) {
                        $outB = Invoke-PhpWithRandomExceptionBridge {
                            return [AllPhp.RandomRuntime.PhpRandomOps]::GetBytes($nat, [int]$lenArg)
                        }
                        return [AllPhp.ByteValues.PhpBytes]::FromBytes($outB)
                    }
                    $needLen = [int]$lenArg
                    $resBuf = [byte[]]::new($needLen)
                    $pos = 0
                    while ($pos -lt $needLen) {
                        $chunk = Read-PhpUserRandomRawBytes $engObj
                        $take = [Math]::Min([Math]::Min($chunk.Length, 8), $needLen - $pos)
                        [System.Buffer]::BlockCopy($chunk, 0, $resBuf, $pos, $take)
                        $pos += $take
                    }
                    return [AllPhp.ByteValues.PhpBytes]::FromBytes($resBuf)
                }
                'Random\Randomizer::getBytesFromString' {
                    $engObj = $self.Props['engine']
                    $alphaBytes = (To-PhpBytes $evalArgs[2]).ToArray()
                    $lenArg = [long]$evalArgs[3]
                    if ($alphaBytes.Length -eq 0) {
                        Throw-PhpError 'ValueError' 'Random\Randomizer::getBytesFromString(): Argument #1 ($string) must not be empty'
                    }
                    if ($lenArg -lt 1) {
                        Throw-PhpError 'ValueError' 'Random\Randomizer::getBytesFromString(): Argument #2 ($length) must be greater than 0'
                    }
                    $nat = Get-PhpNativeRandomEngine $engObj
                    if ($null -ne $nat) {
                        $outB = Invoke-PhpWithRandomExceptionBridge {
                            return [AllPhp.RandomRuntime.PhpRandomOps]::GetBytesFromString($nat, $alphaBytes, [int]$lenArg)
                        }
                        return [AllPhp.ByteValues.PhpBytes]::FromBytes($outB)
                    }
                    $needLen = [int]$lenArg
                    $resBuf = [byte[]]::new($needLen)
                    if ($alphaBytes.Length -le 256) {
                        $maxOff = $alphaBytes.Length - 1
                        $mask = $maxOff
                        $mask = $mask -bor ($mask -shr 1)
                        $mask = $mask -bor ($mask -shr 2)
                        $mask = $mask -bor ($mask -shr 4)
                        $pos = 0
                        $failures = 0
                        while ($pos -lt $needLen) {
                            $chunk = Read-PhpUserRandomRawBytes $engObj
                            $take = [Math]::Min($chunk.Length, 8)
                            for ($ci = 0; $ci -lt $take -and $pos -lt $needLen; $ci++) {
                                $off = [int]$chunk[$ci] -band $mask
                                if ($off -le $maxOff) {
                                    $resBuf[$pos++] = $alphaBytes[$off]
                                    $failures = 0
                                } else {
                                    $failures++
                                    if ($failures -gt 50) {
                                        Throw-PhpError 'Random\BrokenRandomEngineError' 'Failed to generate an acceptable random number in 50 attempts'
                                    }
                                }
                            }
                        }
                    } else {
                        [long]$maxIdx = [long]($alphaBytes.Length - 1)
                        for ($pos = 0; $pos -lt $needLen; $pos++) {
                            $off = [int](Invoke-PhpUserRangeInt $engObj ([long]0) $maxIdx)
                            $resBuf[$pos] = $alphaBytes[$off]
                        }
                    }
                    return [AllPhp.ByteValues.PhpBytes]::FromBytes($resBuf)
                }
                'Random\Randomizer::shuffleBytes' {
                    $engObj = $self.Props['engine']
                    $inBytes = (To-PhpBytes $evalArgs[2]).ToArray()
                    $nat = Get-PhpNativeRandomEngine $engObj
                    if ($null -ne $nat) {
                        $outB = Invoke-PhpWithRandomExceptionBridge {
                            return [AllPhp.RandomRuntime.PhpRandomOps]::ShuffleBytes($nat, $inBytes)
                        }
                        return [AllPhp.ByteValues.PhpBytes]::FromBytes($outB)
                    }
                    $buf = [byte[]]::new($inBytes.Length)
                    if ($inBytes.Length -gt 0) { [System.Buffer]::BlockCopy($inBytes, 0, $buf, 0, $inBytes.Length) }
                    for ($si = $buf.Length - 1; $si -gt 0; $si--) {
                        $sj = [int](Invoke-PhpUserRangeInt $engObj ([long]0) ([long]$si))
                        $tmp = $buf[$si]; $buf[$si] = $buf[$sj]; $buf[$sj] = $tmp
                    }
                    return [AllPhp.ByteValues.PhpBytes]::FromBytes($buf)
                }
                'Random\Randomizer::shuffleArray' {
                    $engObj = $self.Props['engine']
                    $arr = $evalArgs[2]
                    $cnt = $arr.Items.Count
                    $outArr = New-PhpArray
                    if ($cnt -eq 0) { return $outArr }
                    $nat = Get-PhpNativeRandomEngine $engObj
                    if ($null -ne $nat) {
                        $idxs = Invoke-PhpWithRandomExceptionBridge {
                            return [AllPhp.RandomRuntime.PhpRandomOps]::ShuffleIndices($nat, $cnt)
                        }
                    } else {
                        $idxs = [int[]]::new($cnt)
                        for ($si = 0; $si -lt $cnt; $si++) { $idxs[$si] = $si }
                        for ($si = $cnt - 1; $si -gt 0; $si--) {
                            $sj = [int](Invoke-PhpUserRangeInt $engObj ([long]0) ([long]$si))
                            $tmp = $idxs[$si]; $idxs[$si] = $idxs[$sj]; $idxs[$sj] = $tmp
                        }
                    }
                    $vals = [object[]]::new($cnt)
                    $vi = 0
                    foreach ($ak in $arr.Items.Keys) {
                        $v = $arr.Items[$ak]
                        if (Is-PhpRefCell $v) { $v = $v.Value }
                        $vals[$vi++] = $v
                    }
                    for ($si = 0; $si -lt $cnt; $si++) {
                        Set-PhpArrayItem $outArr $null (Copy-PhpValue $vals[$idxs[$si]]) $true
                    }
                    return $outArr
                }
                'Random\Randomizer::pickArrayKeys' {
                    $engObj = $self.Props['engine']
                    $arr = $evalArgs[2]
                    $numArg = [long]$evalArgs[3]
                    $cnt = $arr.Items.Count
                    if ($cnt -eq 0) {
                        Throw-PhpError 'ValueError' 'Random\Randomizer::pickArrayKeys(): Argument #1 ($array) must not be empty'
                    }
                    if ($numArg -lt 1 -or $numArg -gt $cnt) {
                        Throw-PhpError 'ValueError' 'Random\Randomizer::pickArrayKeys(): Argument #2 ($num) must be between 1 and the number of elements in argument #1 ($array)'
                    }
                    $pickN = [int]$numArg
                    $nat = Get-PhpNativeRandomEngine $engObj
                    if ($null -ne $nat) {
                        $pickedIdxs = Invoke-PhpWithRandomExceptionBridge {
                            return [AllPhp.RandomRuntime.PhpRandomOps]::PickArrayIndices($nat, $cnt, $pickN)
                        }
                    } else {
                        if ($pickN -eq $cnt) {
                            $pickedIdxs = [int[]]::new($cnt)
                            for ($pi = 0; $pi -lt $cnt; $pi++) { $pickedIdxs[$pi] = $pi }
                        } elseif ($pickN -eq 1) {
                            $pickedIdxs = [int[]]@( [int](Invoke-PhpUserRangeInt $engObj ([long]0) ([long]($cnt - 1))) )
                        } else {
                            $complement = ($pickN -gt [int]($cnt / 2))
                            $target = if ($complement) { $cnt - $pickN } else { $pickN }
                            $pickedFlags = [bool[]]::new($cnt)
                            [long]$maxIdx = [long]($cnt - 1)
                            for ($pi = 0; $pi -lt $target; $pi++) {
                                $ri = [int](Invoke-PhpUserRangeInt $engObj ([long]0) $maxIdx)
                                $attempts = 0
                                while ($pickedFlags[$ri]) {
                                    $attempts++
                                    if ($attempts -gt 50) {
                                        Throw-PhpError 'Random\BrokenRandomEngineError' 'Failed to generate an acceptable random number in 50 attempts'
                                    }
                                    $ri = [int](Invoke-PhpUserRangeInt $engObj ([long]0) $maxIdx)
                                }
                                $pickedFlags[$ri] = $true
                            }
                            $pickedIdxs = [int[]]::new($pickN)
                            $rp = 0
                            for ($pi = 0; $pi -lt $cnt; $pi++) {
                                if ($pickedFlags[$pi] -ne $complement) { $pickedIdxs[$rp++] = $pi }
                            }
                        }
                    }
                    $keysList = [object[]]::new($cnt)
                    $ki = 0
                    foreach ($ak in $arr.Items.Keys) { $keysList[$ki++] = $ak }
                    $outArr = New-PhpArray
                    foreach ($pi in $pickedIdxs) {
                        $kObj = $keysList[$pi]
                        $phpKeyVal = if ($kObj.IsInteger) { [long]$kObj.IntegerValue } else { $kObj.BytesValue }
                        Set-PhpArrayItem $outArr $null $phpKeyVal $true
                    }
                    return $outArr
                }
            }
            throw "ALL PHP: Unknown internal dispatch '$op'"
            } finally {
                if ($restoredCallerSite) {
                    $state.Line = $savedDispLine
                    $state.ScriptName = $savedDispScript
                }
            }
        }

        # ----Universal Polyglot Runtime Bridge (ALL <-> PHP <-> Future Languages) ----
        function Ensure-AllPolyglotContext {
            if ($null -eq $global:AllPolyglotContext) {
                $global:AllPolyglotContext = @{
                    SharedVars = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                    AllFunctions = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                    PhpFunctions = [System.Collections.Generic.Dictionary[string,object]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
                    PhpClasses = [System.Collections.Generic.Dictionary[string,object]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
                    PhpInterfaces = [System.Collections.Generic.Dictionary[string,object]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
                    PhpTraits = [System.Collections.Generic.Dictionary[string,object]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
                    PhpConstants = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                    AllAdapter = $null
                    PhpAdapter = $null
                    PendingAllCall = $null
                    PendingAllResult = $null
                }
            }
            if (-not $global:AllPolyglotContext.ContainsKey('PhpBuiltinNames') -or $null -eq $global:AllPolyglotContext['PhpBuiltinNames']) {
                $global:AllPolyglotContext['PhpBuiltinNames'] = $phpBuiltinNames
            }
            return $global:AllPolyglotContext
        }
        function Convert-PhpValueToAllPolyglot($val) {
            if (Is-PhpRefCell $val) { $val = $val.Value }
            if ($null -eq $val -or $val -is [bool]) { return $val }
            if ($val -is [long]) { return [decimal]$val }
            if ($val -is [double]) { return $val }
            if ($val -is [AllPhp.ByteValues.PhpBytes]) {
                $utfText = $null
                if ($val.TryDecodeUtf8([ref]$utfText)) { return $utfText }
                return ('__ALL_PHP_B64__:' + $val.ToBase64())
            }
            if ($val -is [string]) { return $val }
            if (Is-PhpArray $val) {
                $isList = $true
                $idx = [long]0
                foreach ($k in $val.Items.Keys) {
                    if (-not $k.IsInteger -or $k.IntegerValue -ne $idx) { $isList = $false; break }
                    $idx++
                }
                if ($isList) {
                    $items = [System.Collections.Generic.List[object]]::new()
                    foreach ($k in $val.Items.Keys) {
                        [void]$items.Add((Convert-PhpValueToAllPolyglot $val.Items[$k]))
                    }
                    return [pscustomobject]@{ AllType='list'; Items=$items }
                } else {
                    $dict = [System.Collections.Specialized.OrderedDictionary]::new([System.StringComparer]::Ordinal)
                    foreach ($k in $val.Items.Keys) {
                        $dict[(Get-PhpKeyHostText $k)] = (Convert-PhpValueToAllPolyglot $val.Items[$k])
                    }
                    return [pscustomobject]@{ AllType='map'; Items=$dict }
                }
            }
            if (Is-PhpObject $val) {
                $dict = [System.Collections.Specialized.OrderedDictionary]::new([System.StringComparer]::Ordinal)
                foreach ($k in $val.Props.Keys) {
                    $dict[[string]$k] = (Convert-PhpValueToAllPolyglot $val.Props[$k])
                }
                return [pscustomobject]@{ AllType='map'; Items=$dict; PhpObject=$val; PhpClass=$val.Class }
            }
            return $val
        }
        function Test-PhpPolyglotEqual($a, $b) {
            if ($null -eq $a -and $null -eq $b) { return $true }
            if ($null -eq $a -or $null -eq $b) { return $false }
            if ($a -is [pscustomobject] -and $a.PSObject.Properties['AllType']) {
                if (-not ($b -is [pscustomobject] -and $b.PSObject.Properties['AllType'])) { return $false }
                if ($a.AllType -cne $b.AllType) { return $false }
                if ($a.AllType -ceq 'list') {
                    if ($a.Items.Count -ne $b.Items.Count) { return $false }
                    for ($i = 0; $i -lt $a.Items.Count; $i++) {
                        if (-not (Test-PhpPolyglotEqual $a.Items[$i] $b.Items[$i])) { return $false }
                    }
                    return $true
                }
                if ($a.AllType -ceq 'map') {
                    if ($a.PSObject.Properties['PhpObject'] -or $b.PSObject.Properties['PhpObject']) {
                        return [object]::ReferenceEquals($a.PhpObject, $b.PhpObject)
                    }
                    if ($a.Items.Count -ne $b.Items.Count) { return $false }
                    foreach ($k in $a.Items.Keys) {
                        if (-not $b.Items.Contains($k)) { return $false }
                        if (-not (Test-PhpPolyglotEqual $a.Items[$k] $b.Items[$k])) { return $false }
                    }
                    return $true
                }
            }
            return ($a -ceq $b)
        }
        function Convert-AllPolyglotValueToPhp($val) {
            if ($null -eq $val -or $val -is [bool]) { return $val }
            if ($val -is [long]) { return $val }
            if ($val -is [int]) { return [long]$val }
            if ($val -is [decimal]) {
                $scale = ([decimal]::GetBits($val)[3] -shr 16) -band 0xFF
                if ($scale -eq 0 -and $val -ge $phpIntMinDec -and $val -le $phpIntMaxDec) {
                    return [long]$val
                }
                return [double]$val
            }
            if ($val -is [double]) { return $val }
            if ($val -is [string]) {
                if ($val.StartsWith('__ALL_PHP_B64__:', [System.StringComparison]::Ordinal)) {
                    return [AllPhp.ByteValues.PhpBytes]::FromBase64($val.Substring(16))
                }
                return (To-PhpBytes $val)
            }
            if ($val -is [AllPhp.ByteValues.PhpBytes]) { return $val }
            if ($val -is [pscustomobject] -and $val.PSObject.Properties['PhpType']) { return $val }
            if ($val -is [pscustomobject] -and $val.PSObject.Properties['AllType']) {
                if ($val.AllType -ceq 'list') {
                    $arr = New-PhpArray
                    foreach ($item in $val.Items) {
                        Set-PhpArrayItem $arr $null (Convert-AllPolyglotValueToPhp $item) $true
                    }
                    return $arr
                }
                if ($val.AllType -ceq 'map') {
                    if ($val.PSObject.Properties['PhpObject'] -and $null -ne $val.PhpObject) {
                        $phpObj = $val.PhpObject
                        foreach ($k in $val.Items.Keys) {
                            $kStr = [string]$k
                            $hasProp = if ($phpObj.Props -is [System.Collections.Specialized.OrderedDictionary]) { $phpObj.Props.Contains($kStr) } else { $phpObj.Props.ContainsKey($kStr) }
                            if (-not $hasProp -or -not (Test-PhpPolyglotEqual (Convert-PhpValueToAllPolyglot $phpObj.Props[$kStr]) $val.Items[$k])) {
                                $phpObj.Props[$kStr] = Convert-AllPolyglotValueToPhp $val.Items[$k]
                            }
                        }
                        return $phpObj
                    }
                    $arr = New-PhpArray
                    foreach ($k in $val.Items.Keys) {
                        Set-PhpArrayItem $arr ([string]$k) (Convert-AllPolyglotValueToPhp $val.Items[$k]) $false
                    }
                    return $arr
                }
                if ($val.AllType -ceq 'vector') {
                    $arr = New-PhpArray
                    foreach ($v in $val.Values) { Set-PhpArrayItem $arr $null ([double]$v) $true }
                    return $arr
                }
            }
            return $val
        }
        function Sync-PhpStateToPolyglot {
            $ctx = Ensure-AllPolyglotContext
            foreach ($varName in @($state.Globals.Keys)) {
                if ($varName -in @('argc','argv','_SERVER','this')) { continue }
                $allVal = Convert-PhpValueToAllPolyglot $state.Globals[$varName]
                $ctx.SharedVars[$varName] = $allVal
            }
            foreach ($varName in @($state.Vars.Keys)) {
                if ($varName -in @('argc','argv','_SERVER','this')) { continue }
                $allVal = Convert-PhpValueToAllPolyglot $state.Vars[$varName]
                $ctx.SharedVars[$varName] = $allVal
            }
            foreach ($fnName in @($state.Functions.Keys)) {
                $ctx.PhpFunctions[$fnName] = $state.Functions[$fnName]
            }
            foreach ($clsName in @($state.Classes.Keys)) {
                $ctx.PhpClasses[$clsName] = $state.Classes[$clsName]
            }
            foreach ($ifName in @($state.Interfaces.Keys)) {
                $ctx.PhpInterfaces[$ifName] = $state.Interfaces[$ifName]
            }
            foreach ($trName in @($state.Traits.Keys)) {
                $ctx.PhpTraits[$trName] = $state.Traits[$trName]
            }
            foreach ($cName in @($state.Constants.Keys)) {
                $ctx.PhpConstants[$cName] = Convert-PhpValueToAllPolyglot $state.Constants[$cName]
            }
        }
        function Sync-PolyglotToPhpState {
            if ($null -eq $global:AllPolyglotContext) { return }
            $ctx = $global:AllPolyglotContext
            if ($ctx.ContainsKey('PhpFunctions')) {
                foreach ($fnName in @($ctx.PhpFunctions.Keys)) {
                    if (-not $state.Functions.ContainsKey($fnName)) { $state.Functions[$fnName] = $ctx.PhpFunctions[$fnName] }
                }
            }
            if ($ctx.ContainsKey('PhpInterfaces')) {
                foreach ($ifName in @($ctx.PhpInterfaces.Keys)) {
                    if (-not $state.Interfaces.ContainsKey($ifName)) { $state.Interfaces[$ifName] = $ctx.PhpInterfaces[$ifName] }
                }
            }
            if ($ctx.ContainsKey('PhpTraits')) {
                foreach ($trName in @($ctx.PhpTraits.Keys)) {
                    if (-not $state.Traits.ContainsKey($trName)) { $state.Traits[$trName] = $ctx.PhpTraits[$trName] }
                }
            }
            if ($ctx.ContainsKey('PhpClasses')) {
                foreach ($clsName in @($ctx.PhpClasses.Keys)) {
                    if (-not $state.Classes.ContainsKey($clsName)) { $state.Classes[$clsName] = $ctx.PhpClasses[$clsName] }
                }
            }
            if ($ctx.ContainsKey('PhpConstants')) {
                foreach ($cName in @($ctx.PhpConstants.Keys)) {
                    if (-not $state.Constants.ContainsKey($cName)) { $state.Constants[$cName] = Convert-AllPolyglotValueToPhp $ctx.PhpConstants[$cName] }
                }
            }
            foreach ($varName in @($ctx.SharedVars.Keys)) {
                if ($varName -in @('argc','argv','_SERVER','this')) { continue }
                $phpVal = Convert-AllPolyglotValueToPhp $ctx.SharedVars[$varName]
                $state.Globals[$varName] = Copy-PhpValue $phpVal
                if (-not [object]::ReferenceEquals($state.Vars, $state.Globals)) {
                    $state.Vars[$varName] = Copy-PhpValue $phpVal
                }
            }
        }
