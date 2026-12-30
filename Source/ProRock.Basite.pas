unit ProRock.Basite;

// Objects described by their RTTI metadata: TBasite, TBasiteList, the MetaBank, presence of values

interface

{$DEFINE PROROCK}

uses System.Classes, System.Rtti, Generics.Collections, System.Generics.Defaults, System.SysUtils, System.SyncObjs, System.IniFiles,
  System.Math, System.TypInfo,
  ProRock.Utility;

const
  cProRockVersion = '1.8.0';
  // raised only when regenerating brings something; generated units compare it in {$IF} and warn
  cProRockCodeLevel = 1;

  // TBasite.AutoInitMaxDepth range: 1 - library code needs non-recursive paths (Envelope.Body); above 5 only costs memory
  cAutoInitMaxDepthMin = 1;
  cAutoInitMaxDepthMax = 5;

  cBasiteDefaultNaming = TNaming.nCamelCase;
  cBasiteListPattern = 'TBasiteList<[A-Za-z0-9_.]+>';
  cBasiteListNameLength = Length('TBasiteList');
  cBasiteValueListPattern = 'TBasiteValueList<[A-Za-z0-9_.]+>';

type
  {$REGION 'ProRock.Utility types aliases'}
  TNaming = ProRock.Utility.TNaming;
  {$ENDREGION}

  TBaseTypeAttribute = class(TCustomAttribute)
  private
    fBaseType: string;
  public
    constructor Create(const aBaseType: string);
    property BaseType: string read fBaseType;
  end;

  // a number written without an exponent; types based on it inherit that (xs:decimal has none, xs:double may)
  TPlainNumberAttribute = class(TCustomAttribute);

  TNameAttribute = class(TCustomAttribute)
  private
    fCustomName: string;
  public
    constructor Create(const aCustomName: string);
    property CustomName: string read fCustomName;
  end;

  TDefaultAttribute = class(TCustomAttribute)
  private
    fDefaultValue: variant;
  public
    constructor Create(const aDefaultValue: Int64); overload;
    constructor Create(const aDefaultValue: Extended); overload;
    constructor Create(const aDefaultValue: string); overload;
    constructor Create(const aDefaultValue: boolean); overload;

    property DefaultValue: variant read fDefaultValue;
  end;

  // value is serialized even when it equals the default one
  TRequiredAttribute = class(TCustomAttribute);

  // a member of a choice (xs:choice): one of its members is present; members share the group name
  TChoiceAttribute = class(TCustomAttribute)
  private
    fGroup: string;
  public
    constructor Create(const aGroup: string);
    property Group: string read fGroup;
  end;

  TEnumCaptionAttribute = class(TCustomAttribute)
  private
    fCaption, fCustomCaption: string;
  public
    constructor Create(const aCaption, aCustomCaption: string);
    property Caption: string read fCaption;
    property CustomCaption: string read fCustomCaption;
  end;

  // the naming of an enumeration's items; [TEnumCaption] still wins per item. Not a TNaming: that one is about the type's own name
  TEnumNamingAttribute = class(TCustomAttribute)
  private
    fNaming: TNaming;
  public
    constructor Create(aNaming: TNaming);
    property Naming: TNaming read fNaming;
  end;

  TValueAliasAttribute = class(TCustomAttribute)
  protected
    fAlias: string;
    fValue: variant;
  public
    constructor Create(const aValue: Int64; const aAlias: string); overload;
    constructor Create(const aValue, aAlias: string); overload;
    constructor Create(const aValue: Extended; const aAlias: string); overload;

    property Value: variant read fValue;
    property Alias: string read fAlias;
  end;

  TMeta = class;
  TMetaType = class;
  TMetaClass = class;
  TMetaBasite = class;
  TMetaBasiteList = class;
  TBasiteClass = class of TBasite;

  TProperty = class;
  TBasite = class;

  // a child's place in the order of an object's children across its properties, kept where a format needs it
  TBasiteOrderItem = record
    Child: TProperty; // nil: an object outside the metadata (xs:any) or a format's own item
    Element: TBasite; // the child object; nil for a value (Index: its place among Child's values)
    Format: byte; // 0 - a child; above 0 - the format's own kind, with its Text and Index
    Text: string;
    Index: integer;
  end;

  TBasite = class abstract(TPersistent)
  private
    class var fAutoInitMaxDepth: cardinal;

    class constructor Create;
    class procedure SetAutoInitMaxDepth(aValue: cardinal); static;
  private
    // presence: one bit per TProperty.Index - 0..63 inline, 64 and above in fPresentMore (created with the first one)
    fPresent: UInt64;
    fPresentMore: TArray<UInt64>;
    fChildOrder: TList<TBasiteOrderItem>; // created by a format with the first item

    function GetPresentBit(aIndex: integer): boolean; inline;
    procedure SetPresentBit(aIndex: integer; aPresent: boolean);
    function FindProperty(aField: Pointer; out aProperty: TProperty): boolean; overload;
    function FindProperty(const aName: string; out aProperty: TProperty): boolean; overload;
    function GetPresent(aField: Pointer): boolean;
    // a present property's values here and in aOther, of this class
    function SameProperty(aOther: TBasite; aProperty: TProperty): boolean;
    function PropertyHash(aProperty: TProperty): integer;
    function SameChildOrder(aOther: TBasite): boolean;
    procedure CopyChildOrder(aSource: TBasite; aCommon: TMetaBasite);
    procedure DropFromChildOrder(aProperty: TProperty);
  public
    class function ClassParent: TBasiteClass; inline;
    class function Meta: TMetaBasite;

    // How often one type may repeat on a path when nested objects are created with their parent: 1 to 5, default 1; set once at startup
    class property AutoInitMaxDepth: cardinal read fAutoInitMaxDepth write SetAutoInitMaxDepth;

  private
    constructor CreateNested(aBreadcrumbs: TSummaryDictionary<TMetaBasite>);
    procedure CreateProperties(var aBreadcrumbs: TSummaryDictionary<TMetaBasite>);
  protected
    procedure Initialize; virtual;
    procedure Deinitialize; virtual;
    // one of its lists lets go of a child, or of all of them (aList's items still there): the child's item leaves the order
    procedure ChildRemoved(aChild: TBasite); virtual;
    procedure ChildrenRemoved(aList: TObject); virtual;
    // the children's order across the properties, nil while none is kept; a format creates it (aCreate) and fills it
    function ChildOrder(aCreate: boolean = False): TList<TBasiteOrderItem>;
    // the item's object is still its property's (a single object replaced in code is not): compared, never followed
    function ChildHeld(const aItem: TBasiteOrderItem): boolean;
    // aSource's item for this copy of it; False - left out, the default for an object outside the metadata
    function CopyOrderItem(aSource: TBasite; var aItem: TBasiteOrderItem): boolean; virtual;
    // a lazy property's getter: creates the object on first access - Result := TPatientE(Lazy(fPatient, TPatientE))
    function Lazy(var aField; aClass: TBasiteClass): TBasite;
    // aSource's content into this object, which has none (new or cleared): aCommon's properties, the class both have
    procedure CopyFrom(aSource: TBasite; aCommon: TMetaBasite); virtual;
  public
    constructor Create; virtual;
    destructor Destroy; override;

    function ClassType: TBasiteClass;
    procedure Clear; overload; virtual;
    // a copy of aSource's content, presence too; aSource of this class, an ancestor or a descendant, another class raises EConvertError
    procedure Assign(aSource: TPersistent); override;
    // a new object of this class with this one's content: copy := Column.Clone<TColCT>
    function Clone: TBasite; overload;
    function Clone<T: TBasite>: T; overload;

    // the same content as the writer writes it (NaN equals NaN); Equals stays by address, so TList.IndexOf and Remove do too
    function SameAs(aOther: TBasite): boolean; virtual;
    // the present properties' values: equal for objects SameAs gives True for
    function ContentHash: integer;
    // for a dictionary keyed by content: TDictionary<TXfCT, integer>.Create(TXfCT.ContentComparer<TXfCT>)
    class function ContentComparer<T: TBasite>: IEqualityComparer<T>;
    function IsEmptyOrDefault: boolean; virtual;
    function AssignProperty(const aName, aValue: string): boolean; inline;

    // absent vs default: what the writer writes. A property by its address (@Patient.Gender) or name; a wrong one returns False
    property Present[aField: Pointer]: boolean read GetPresent;
    function IsPresent(const aName: string): boolean; overload;
    function IsPresent(aProperty: TProperty): boolean; overload;
    // marks a property present - its value stays as it is: Patient.Count := 0; Patient.SetPresent(@Patient.Count)
    function SetPresent(aField: Pointer): boolean; overload;
    function SetPresent(const aName: string): boolean; overload;
    function SetPresent(aProperty: TProperty): boolean; overload;
    // removes a property: its default value (an object cleared, a list emptied) and absent
    function Clear(aField: Pointer): boolean; overload;
    function Clear(const aName: string): boolean; overload;
    function Clear(aProperty: TProperty): boolean; overload;
    // anything present in the object: what makes an optional object written
    function HasContent: boolean; virtual;

    // the present member of a choice group ([TChoice]): its property, or its object (nil for a value); '' - the class's only choice
    function ChosenProperty(const aGroup: string = ''): TProperty;
    function Chosen(const aGroup: string = ''): TBasite;
  end;

  PBasite = ^TBasite;

  // an index and a count as the RTL's lists have them
  TBasiteIndex = {$IF CompilerVersion >= 36}NativeInt{$ELSE}integer{$IFEND};

  // the inside of TBasiteList<T>, one code for every T: nothing here is for use from outside
  TBasiteListCore = record
  private
    fItems: TArray<Pointer>;
    fCount: TBasiteIndex;
    fOwner: TBasite;
    class procedure RangeError; static;
    // an odd slot value is a mark, an item not made yet: never an object, never freed, the owner never told of it
    class function IsMark(aItem: Pointer): boolean; static; inline;
    procedure CheckIndex(aIndex: TBasiteIndex); inline;
    procedure SetCapacity(aValue: TBasiteIndex);
    procedure Insert(aIndex: TBasiteIndex; aItem: Pointer);
    // the item out of the list, its owner told, not freed
    function Take(aIndex: TBasiteIndex): Pointer;
    procedure Drop(aIndex: TBasiteIndex);
    procedure Put(aIndex: TBasiteIndex; aItem: Pointer);
    function IndexOf(aItem: Pointer): TBasiteIndex;
    procedure Exchange(aIndex, aOther: TBasiteIndex);
    procedure Clear(aList: TObject);
    // the unread slot's item made by its list and put in
    function Read(aList: TObject; aIndex: TBasiteIndex): Pointer;
    procedure ReadRange(aList: TObject; aIndex, aCount: TBasiteIndex);
  end;

  // a list of objects that owns them: the RTL's list members by name, on a list of our own
  TBasiteList<T: TBasite, constructor> = class(TEnumerable<T>)
  private
    fCore: TBasiteListCore;
    function GetCapacity: TBasiteIndex; inline;
    procedure SetCapacity(aValue: TBasiteIndex); inline;
    function GetItem(aIndex: TBasiteIndex): T; inline;
    procedure SetItem(aIndex: TBasiteIndex; const aValue: T); inline;
  protected
    function DoGetEnumerator: TEnumerator<T>; override;
    // for a list that makes its items late: an unread item is a number of the list's own, kept in the item's place
    function AddUnread(aMark: NativeUInt): TBasiteIndex;
    function IsUnread(aIndex: TBasiteIndex; out aMark: NativeUInt): boolean; overload;
    // the item of this number, asked once, when the item is first wanted; not to touch the list
    function ReadItem(aMark: NativeUInt): TBasite; virtual;
  public type
    TEnumerator = class(TEnumerator<T>)
    private
      fList: TBasiteList<T>;
      fIndex: TBasiteIndex;
      function GetCurrent: T; inline;
    protected
      function DoGetCurrent: T; override;
      function DoMoveNext: boolean; override;
    public
      constructor Create(aList: TBasiteList<T>);
      function MoveNext: boolean; inline;
      property Current: T read GetCurrent;
    end;
  public
    class function Meta: TMetaBasiteList; inline;
  public
    constructor Create; virtual;
    destructor Destroy; override;

    function GetEnumerator: TEnumerator; reintroduce; inline;
    function IsEmpty: boolean; inline;
    function Add(const aValue: T): TBasiteIndex; inline;
    procedure AddRange(const aCollection: TEnumerable<T>);
    procedure Insert(aIndex: TBasiteIndex; const aValue: T); inline;
    // the item freed
    procedure Delete(aIndex: TBasiteIndex); inline;
    // the item freed; its index, -1 when it is not here
    function Remove(const aValue: T): TBasiteIndex;
    // the item taken out alive: the caller's from now on; nil when it is not here
    function Extract(const aValue: T): T;
    procedure Exchange(aIndex, aOther: TBasiteIndex); inline;
    // all items freed; the owner hears it once, not per item
    procedure Clear; virtual;

    function First: T; inline;
    function Last: T; inline;
    function IndexOf(const aValue: T): TBasiteIndex; inline;
    function Contains(const aValue: T): boolean; inline;
    function ToArray: TArray<T>; override;
    procedure Sort(const aComparer: IComparer<T>); overload;
    procedure Sort(const aComparer: IComparer<T>; aIndex, aCount: TBasiteIndex); overload;
    // the item is not made yet (a list read lazily); asking does not make it
    function IsUnread(aIndex: TBasiteIndex): boolean; overload;
    // every item made
    procedure ReadAll;

    property Count: TBasiteIndex read fCore.fCount;
    property Capacity: TBasiteIndex read GetCapacity write SetCapacity;
    // a new value frees the item it replaces
    property Items[aIndex: TBasiteIndex]: T read GetItem write SetItem; default;
    // the object whose property the list is, told what leaves it (set by the runtime; nil for a list of its own)
    property Owner: TBasite read fCore.fOwner write fCore.fOwner;
  end;

  TBasiteList = TBasiteList<TBasite>;
  PBasiteList = ^TBasiteList;

  // how the runtime reaches a value list of any T: read once per list class (TBasiteValueList<T>.Access, through RTTI)
  TBasiteValueListAccess = record
    ItemType: PTypeInfo;
    New: function(aClass: TClass): TObject;
    Count: function(aList: TObject): integer;
    Item: function(aList: TObject; aIndex: integer): Pointer; // the item's memory
    Add: function(aList: TObject): Pointer; // a new item (zero, empty), its memory
    Delete: procedure(aList: TObject; aIndex: integer);
    Clear: procedure(aList: TObject);
    AddAll: procedure(aTarget, aSource: TObject); // aSource's items added to aTarget, as T (strings too)
    Equal: function(aList, aOther: TObject): boolean; // the same items in the same order, by T's default comparer
    Hash: function(aList: TObject): integer;
  end;

  // a list of plain values - a repeating element of a simple type: strings, numbers, enumerations (a TList<T>)
  TBasiteValueList<T> = class(TList<T>)
  private
    class function DoNew(aClass: TClass): TObject; static;
    class function DoCount(aList: TObject): integer; static;
    class function DoItem(aList: TObject; aIndex: integer): Pointer; static;
    class function DoAdd(aList: TObject): Pointer; static;
    class procedure DoDelete(aList: TObject; aIndex: integer); static;
    class procedure DoClear(aList: TObject); static;
    class procedure DoAddAll(aTarget, aSource: TObject); static;
    class function DoEqual(aList, aOther: TObject): boolean; static;
    class function DoHash(aList: TObject): integer; static;
  public
    class function Access: TBasiteValueListAccess; static;
  end;

  TPropertyType = (ptNotSupported, ptData, ptBasite, ptBasiteList, ptDataList);

  TPropertyExtension = class;

  TProperty = class abstract
  private
    fParentMeta: TMetaBasite;
    fName: string;
    fIndex: integer;
    fMeta: TMeta;
    fRttiProperty: TRttiProperty;
    fPropertyType: TPropertyType;
    fIsInherited: boolean;
    fRequired: boolean;
    fChoice: string;
    fLazy: boolean;
    fExtensions: TObjectList<TPropertyExtension>;

    fFieldOffset: cardinal;
    fGetterIsField, fSetterIsField: boolean;
    fGetterAddress, fSetterAddress: Pointer;
  public
    constructor Create(aParentMeta: TMetaBasite; aProperty: TRttiProperty; aIsInherited: boolean = False;
      aNaming: TNaming = cBasiteDefaultNaming); virtual;
    destructor Destroy; override;

    property ParentMeta: TMetaBasite read fParentMeta;
    property Name: string read fName;
    property Index: integer read fIndex; // position in the class's Meta.Properties (its presence bit)
    property RttiProperty: TRttiProperty read fRttiProperty;
    property Meta: TMeta read fMeta;
    property PropertyType: TPropertyType read fPropertyType;
    property IsInherited: boolean read fIsInherited;
    property Required: boolean read fRequired; // [TRequired]: written even when absent
    property Choice: string read fChoice; // [TChoice] group, '' - not a choice member
    // an object property with a getter: not pre-created unless required, its getter creates it (TBasite.Lazy); the runtime uses its field
    property Lazy: boolean read fLazy;
    property Extensions: TObjectList<TPropertyExtension> read fExtensions;

    function DataPointer(aObject: TBasite): Pointer; inline;
  end;

  TPropertyData = class(TProperty)
  private type
    // called with their declared types: float registers differ, a smaller ordinal leaves the upper bits undefined
    TGetterInteger = function: integer of object;
    TGetterInt64 = function: Int64 of object;
    TGetterSingle = function: Single of object;
    TGetterDouble = function: Double of object;
    TGetterExtended = function: Extended of object;
    TGetterComp = function: Comp of object;
    TGetterCurrency = function: Currency of object;
    TGetterString = function: string of object;

    TSetterInteger = procedure(const aValue: integer) of object;
    TSetterInt64 = procedure(const aValue: Int64) of object;
    TSetterSingle = procedure(const aValue: Single) of object;
    TSetterDouble = procedure(const aValue: Double) of object;
    TSetterExtended = procedure(const aValue: Extended) of object;
    TSetterComp = procedure(const aValue: Comp) of object;
    TSetterCurrency = procedure(const aValue: Currency) of object;
    TSetterString = procedure(const aValue: string) of object;
  private
    fDefault: variant;
    fWritable: boolean; // RTTI's IsWritable, asked once

    function MethodAddress(aObject: TBasite; aMethod: Pointer): Pointer; inline;
    function GetterMethod(aObject: TBasite): TMethod; inline;
    function SetterMethod(aObject: TBasite): TMethod; inline;

    // tkInteger and tkEnumeration by their ordinal type, tkInt64 (UInt64 as its bits)
    function ReadOrdinal(aObject: TBasite; aFieldData: Pointer): Int64;
    procedure WriteOrdinal(aObject: TBasite; aFieldData: Pointer; aValue: Int64);
    // tkFloat by its float type, except Currency (Extended is only a Double on Win64 and would lose Currency's digits)
    function ReadFloat(aObject: TBasite; aFieldData: Pointer): Extended;
    procedure WriteFloat(aObject: TBasite; aFieldData: Pointer; const aValue: Extended);
    function ReadCurrency(aObject: TBasite; aFieldData: Pointer): Currency;
    function ReadString(aObject: TBasite; aFieldData: Pointer): string; inline;
    procedure WriteCurrency(aObject: TBasite; aFieldData: Pointer; const aValue: Currency);

    function GetValue(aObject: TBasite): string;
    procedure SetValue(aObject: TBasite; const aValue: string);
    function GetMeta: TMetaType;
    function DefaultFromText(const aText: string): variant;
    // TrySetValue for a property with a setter: apart, its locals would cost the field path every call
    function TrySetBySetter(aObject: TBasite; const aValue: string): boolean;
  public
    constructor Create(aParentMeta: TMetaBasite; aProperty: TRttiProperty; aIsInherited: boolean = False;
      aNaming: TNaming = cBasiteDefaultNaming); override;

    property Meta: TMetaType read GetMeta;
    property Value[aObject: TBasite]: string read GetValue write SetValue; // a value set here is present
    // as Value, but text that does not fit the type gives False, and the default, not present
    function TrySetValue(aObject: TBasite; const aValue: string): boolean;

    procedure SetDefaultValue(aObject: TBasite);
    function ValueIsDefault(aObject: TBasite): boolean;
    // aSource's value into aTarget (presence aside); a read-only property is left
    procedure CopyValue(aSource, aTarget: TBasite);
    // the values of two objects of its class equal; floats by value, NaN equal to NaN
    function SameValue(aObject, aOther: TBasite): boolean;
    // equal for values SameValue gives True for: 0 and -0 alike, every NaN alike
    function ValueHash(aObject: TBasite): integer;
  end;

  TPropertyClass = class abstract(TProperty)
  private
    function GetMeta: TMetaClass;
    function GetTypeClass: TClass;
  public
    property Meta: TMetaClass read GetMeta;
    property TypeClass: TClass read GetTypeClass;

    function ObjectPointer(aParentObject: TBasite): PObject;
  end;

  TPropertyBasite = class(TPropertyClass)
  private
    function GetMeta: TMetaBasite;
    function GetTypeClass: TBasiteClass;
  public
    constructor Create(aParentMeta: TMetaBasite; aProperty: TRttiProperty; aIsInherited: boolean = False;
      aNaming: TNaming = cBasiteDefaultNaming); override;

    property Meta: TMetaBasite read GetMeta;
    property TypeClass: TBasiteClass read GetTypeClass;

    function ObjectPointer(aParentObject: TBasite): PBasite;
  end;

  TPropertyBasiteList = class(TPropertyClass)
  private
    function GetMeta: TMetaBasiteList;
  public
    constructor Create(aParentMeta: TMetaBasite; aProperty: TRttiProperty; aIsInherited: boolean = False;
      aNaming: TNaming = cBasiteDefaultNaming); override;

    property Meta: TMetaBasiteList read GetMeta;

    function ObjectPointer(aParentObject: TBasite): PBasiteList;
  end;

  // a TBasiteValueList<T> property; Meta is the item type
  TPropertyDataList = class(TProperty)
  private
    fAccess: TBasiteValueListAccess;
    function GetMeta: TMetaType;
  public
    constructor Create(aParentMeta: TMetaBasite; aProperty: TRttiProperty; aIsInherited: boolean = False;
      aNaming: TNaming = cBasiteDefaultNaming); override;

    property Meta: TMetaType read GetMeta;

    function ObjectPointer(aParentObject: TBasite): PObject; inline;
    procedure CreateList(aParentObject: TBasite);
    function Count(aParentObject: TBasite): integer;
    function ItemText(aParentObject: TBasite; aIndex: integer): string;
    // a value from its text (as a property of the item type reads it); the list is created when missing, and present
    procedure AddText(aParentObject: TBasite; const aText: string);
    // as AddText, but text that does not fit the item type gives False, nothing added
    function TryAddText(aParentObject: TBasite; const aText: string): boolean;
    procedure ClearList(aParentObject: TBasite);
    // aSource's items added to aTarget's list (created when missing)
    procedure CopyList(aSource, aTarget: TBasite);
    // the same items in both objects' lists (a list not created is empty)
    function SameItems(aObject, aOther: TBasite): boolean;
    function ItemsHash(aObject: TBasite): integer;
  end;

  TPropertyExtension = class abstract
  private
    fProperty: TProperty;
  public
    constructor Create(aProperty: TProperty); virtual;

    property PropertyInfo: TProperty read fProperty;
  end;

  TPropertyList = class(TObjectList<TProperty>)
  public type
    // a record: for-in over the inherited one creates an enumerator object every loop (every object read)
    TEnumerator = record
    private
      fList: TPropertyList;
      fIndex: integer;
      function GetCurrent: TProperty; inline;
    public
      function MoveNext: boolean; inline;
      property Current: TProperty read GetCurrent;
    end;
  private
    fParentMeta: TMetaBasite;
    fHashedList: TDictionary<string, TProperty>;
    fCodeNames: TDictionary<string, TProperty>; // by the name in the code: RTTI's Name builds a string on every call
  public
    constructor Create(aParentMeta: TMetaBasite); reintroduce;
    destructor Destroy; override;

    function Add(aProperty: TProperty): integer; reintroduce;
    function Get(const aName: string; var aProperty: TProperty): boolean; inline;
    function GetByCodeName(const aName: string; var aProperty: TProperty): boolean; inline;
    function GetEnumerator: TEnumerator; reintroduce; inline;
  end;

  TMetaExtension = class;

  TMeta = class abstract
  private
    fRttiType: TRttiType;
    fIsSystem: boolean;
    fNaming: TNaming;
    fSimplifiedName, fFullName, fUnitQualifiedName: string;
    fExtensions: TObjectList<TMetaExtension>;
  public
    constructor Create(aRttiType: TRttiType); virtual;
    destructor Destroy; override;

    property RttiType: TRttiType read fRttiType;
    property IsSystem: boolean read fIsSystem;
    property Naming: TNaming read fNaming;
    property SimplifiedName: string read fSimplifiedName;
    property FullName: string read fFullName;
    property UnitQualifiedName: string read fUnitQualifiedName;
    property Extensions: TObjectList<TMetaExtension> read fExtensions;
  end;

  TMetaType = class(TMeta)
  private
    fValuesAliases: TDualDictionary<variant, string>;
    fOrdType: TOrdType;      // tkInteger, tkEnumeration
    fFloatType: TFloatType;  // tkFloat
    fUnsigned: boolean;      // tkInt64: UInt64
    fIsBoolean: boolean;     // tkEnumeration based on Boolean (xs:boolean): also "1" and "0"
    fEnumNames: THashedStringList;
    fEnumExact: TDictionary<string, integer>; // text -> value, case-sensitive: true and True are two values (OOXML)
    fEnumOwnNaming: boolean; // [TEnumNaming]: a namespace's items naming does not apply
    fBaseType: TMetaType;
    fPlainNumber: boolean;   // [TPlainNumber], its own or through BaseType
    function GetEnumName(aEnumValue: integer): string;
    procedure FillEnumNames(const aDefaultNames: TArray<string>);
    // TextToData's steps, apart: a managed local costs every call of its routine, a branch that never runs too
    function ParseText(const aValue: string; aData: Pointer): boolean;
    function PreparedText(const aText: string): string;
    procedure WriteDefault(aData: Pointer; const aDefault: variant);
  public
    constructor Create(aType: PTypeInfo); reintroduce;
    destructor Destroy; override;

    // the naming of the namespace this enumeration registers in
    procedure SetItemNaming(aNaming: TNaming);

    property BaseType: TMetaType read fBaseType;
    property ValuesAliases: TDualDictionary<variant, string> read fValuesAliases;
    property IsBoolean: boolean read fIsBoolean;

    property EnumName[aEnumValue: integer]: string read GetEnumName;
    function EnumValueDef(const aEnumName: string; aDefault: integer = 0): integer;

    // a value of this type in memory (a field, a list item) as text and back; text that does not fit gives aDefault
    function DataToText(aData: Pointer): string;
    // False: the text does not fit the type - the default written
    function TextToData(const aText: string; aData: Pointer; const aDefault: variant): boolean;

    function IsSystemType: boolean; inline;
  end;

  TMetaClass = class abstract(TMeta)
  private
    fClassItself: TClass;
    fCreateMethod: TRttiMethod;

    procedure SaveMetaClass;
  public
    constructor Create(aClass: TClass); reintroduce; virtual;
    destructor Destroy; override;

    property ClassItself: TClass read fClassItself;
    property CreateMethod: TRttiMethod read fCreateMethod;
  end;

  TMetaBasite = class(TMetaClass)
  private
    fProperties: TPropertyList;

    function GetClassItself: TBasiteClass;
  public
    constructor Create(aClass: TBasiteClass); reintroduce; virtual;
    destructor Destroy; override;

    property ClassItself: TBasiteClass read GetClassItself;
    property Properties: TPropertyList read fProperties;

    // aProperty of a class on this one's line as this class has it; False - this class lacks it; nil gives nil
    function Counterpart(aProperty: TProperty; out aOwn: TProperty): boolean;
  end;

  TMetaBasiteList = class(TMetaClass)
  private
    fItemMeta: TMetaBasite;
  public
    // a new empty list of this class, aOwner's property
    function CreateList(aOwner: TBasite): TBasiteList;

    property ItemMeta: TMetaBasite read fItemMeta;
  end;

  TMetaExtension = class abstract
  private
    fMeta: TMeta;
  public
    constructor Create(aMeta: TMeta); virtual;

    property Meta: TMeta read fMeta;
  end;

  TMetaBankExtension = class abstract
  private
    fIndex: cardinal;
  public
    constructor Create; virtual;

    property ExtensionIndex: cardinal read fIndex;

    function ItemCreate(aMeta: TMeta): TMetaExtension; virtual; abstract;
    function PropertyCreate(aProperty: TProperty): TPropertyExtension; virtual; abstract;
  public
    class procedure RegisterExtension;
  end;

  TMetaBankExtensionClass = class of TMetaBankExtension;

  TMetaBank = class sealed
  private
    // the metadata being built, in Items but not in its classes' slots: whole only when the outermost build ends
    fUnfinished: TList<TMetaClass>;
    fBuilds: integer; // builds within builds

    class var fRttiContext: TRttiContext;

    class constructor Create;
    class destructor Destroy;

    class procedure CreateExtensions(aMeta: TMeta); overload;
    class procedure CreateExtensions(aProperty: TProperty); overload;

    // under the lock, around one build
    procedure BeginBuild;
    procedure EndBuild;
    procedure BuildRaised;
  protected
    class var Instance: TMetaBank;
  public
    class property RttiContext: TRttiContext read fRttiContext;

    class function GetMeta(aClass: TClass): TMeta; inline;

    class function RegisterType(aType: PTypeInfo): TMetaType;
    class function RegisterClass(aClass: TBasiteClass): TMetaBasite;
    class function RegisterList(aListClass: TClass): TMetaBasiteList;
    class function RegisterExtension(aClass: TMetaBankExtensionClass): TMetaBankExtension;

  public
    Locker: TCriticalSection;
    Items: TObjectDictionary<Pointer, TMeta>;
    Extensions: TObjectList<TMetaBankExtension>;

    constructor Create;
    destructor Destroy; override;
  end;

implementation

uses System.Types, System.RegularExpressions, System.StrUtils, System.Variants, System.Hash, System.RTLConsts,
  {$IFDEF MSWINDOWS}Winapi.Windows{$ENDIF}{$IFDEF POSIX}Posix.SysMman, Posix.Unistd{$ENDIF};

function IsBasiteValueListClass(aClass: TClass): boolean;
begin
  while (aClass <> nil) and (aClass <> TObject) do
  begin
    if TRegEx.IsMatch(aClass.ClassName, cBasiteValueListPattern) then
      Exit(True);
    aClass := aClass.ClassParent;
  end;
  Result := False;
end;

function GetBasiteListClass(aClass: TClass): TClass;
begin
  if (aClass = TObject) or (aClass = nil) then
    Result := nil
  else if TRegEx.IsMatch(aClass.ClassName, cBasiteListPattern) then
    Result := aClass
  else
    Result := GetBasiteListClass(aClass.ClassParent);
end;

function ReadOrdinalFieldValue(aFieldData: Pointer; aOrdType: TOrdType): Int64; inline;
begin
  case aOrdType of
    otUByte:
      Result := System.Types.PByte(aFieldData)^;
    otSByte:
      Result := System.PShortInt(aFieldData)^;
    otUWord:
      Result := System.PWord(aFieldData)^;
    otSWord:
      Result := System.PSmallInt(aFieldData)^;
    otSLong:
      Result := System.PInteger(aFieldData)^;
    otULong:
      Result := System.PCardinal(aFieldData)^;
  else
    Result := 0;
  end;
end;

// what Trim would cut: text without it needs no copy
function HasOuterWhitespace(const aText: string): boolean; inline;
begin
  Result := (aText <> '') and ((PChar(aText)^ <= ' ') or (PChar(aText)[Length(aText) - 1] <= ' '));
end;

// apart: FormatSettings.Invariant is a record of strings, a managed temporary for its caller
function TryCurrencyFromText(const aText: string; out aValue: Currency): boolean;
begin
  Result := TryStrToCurr(aText, aValue, FormatSettings.Invariant);
end;

procedure WriteOrdinalFieldValue(aFieldData: Pointer; aOrdType: TOrdType; aValue: Int64); inline;
begin
  case aOrdType of
    otUByte:
      System.Types.PByte(aFieldData)^ := Byte(aValue);
    otSByte:
      System.PShortInt(aFieldData)^ := ShortInt(aValue);
    otUWord:
      System.PWord(aFieldData)^ := Word(aValue);
    otSWord:
      System.PSmallInt(aFieldData)^ := SmallInt(aValue);
    otSLong:
      System.PInteger(aFieldData)^ := Integer(aValue);
    otULong:
      System.PCardinal(aFieldData)^ := Cardinal(aValue);
  end;
end;

// a getter of a smaller ordinal type leaves the upper bits of the integer result undefined
function OrdinalOfType(aValue: integer; aOrdType: TOrdType): Int64; inline;
begin
  case aOrdType of
    otUByte:
      Result := Byte(aValue);
    otSByte:
      Result := ShortInt(aValue);
    otUWord:
      Result := Word(aValue);
    otSWord:
      Result := SmallInt(aValue);
    otULong:
      Result := Cardinal(aValue);
  else
    Result := aValue;
  end;
end;

function OrdinalFitsType(aValue: Int64; aOrdType: TOrdType): boolean; inline;
begin
  case aOrdType of
    otUByte:
      Result := (aValue >= 0) and (aValue <= High(Byte));
    otSByte:
      Result := (aValue >= Low(ShortInt)) and (aValue <= High(ShortInt));
    otUWord:
      Result := (aValue >= 0) and (aValue <= High(Word));
    otSWord:
      Result := (aValue >= Low(SmallInt)) and (aValue <= High(SmallInt));
    otSLong:
      Result := (aValue >= Low(Integer)) and (aValue <= High(Integer));
    otULong:
      Result := (aValue >= 0) and (aValue <= High(Cardinal));
  else
    Result := False;
  end;
end;

{ TChoiceAttribute }

constructor TChoiceAttribute.Create(const aGroup: string);
begin
  fGroup := aGroup;
end;

{ TNameAttribute }

constructor TNameAttribute.Create(const aCustomName: string);
begin
  fCustomName := aCustomName;
end;

{ TDefaultAttribute }

constructor TDefaultAttribute.Create(const aDefaultValue: Int64);
begin
  fDefaultValue := aDefaultValue;
end;

constructor TDefaultAttribute.Create(const aDefaultValue: Extended);
begin
  fDefaultValue := aDefaultValue;
end;

constructor TDefaultAttribute.Create(const aDefaultValue: string);
begin
  fDefaultValue := aDefaultValue;
end;

constructor TDefaultAttribute.Create(const aDefaultValue: boolean);
begin
  fDefaultValue := aDefaultValue;
end;

{ TEnumCaptionAttribute }

constructor TEnumCaptionAttribute.Create(const aCaption, aCustomCaption: string);
begin
  fCaption := aCaption;
  fCustomCaption := aCustomCaption;
end;

{ TEnumNamingAttribute }

constructor TEnumNamingAttribute.Create(aNaming: TNaming);
begin
  fNaming := aNaming;
end;

{ TValueAliasAttribute }

constructor TValueAliasAttribute.Create(const aValue: Int64; const aAlias: string);
begin
  fValue := aValue;
  fAlias := aAlias;
end;

constructor TValueAliasAttribute.Create(const aValue, aAlias: string);
begin
  fValue := aValue;
  fAlias := aAlias;
end;

constructor TValueAliasAttribute.Create(const aValue: Extended; const aAlias: string);
begin
  fValue := aValue;
  fAlias := aAlias;
end;

// by address alone: the order may name a child no longer held, the default comparer would follow a freed pointer
function AddressComparer: IEqualityComparer<TBasite>;
begin
  Result := TEqualityComparer<TBasite>.Construct(
    function(const aLeft, aRight: TBasite): boolean
    begin
      Result := Pointer(aLeft) = Pointer(aRight);
    end,
    function(const aValue: TBasite): integer
    begin
      Result := THashBobJenkins.GetHashValue(aValue, SizeOf(aValue));
    end);
end;

{ TBasite }

function TBasite.AssignProperty(const aName, aValue: string): boolean;
begin
  Result := False;

  var propertyInfo: TProperty;
  if Meta.Properties.Get(aName, propertyInfo) and (propertyInfo.PropertyType = ptData) then
  begin
    TPropertyData(propertyInfo).Value[Self] := aValue;
    Result := True;
  end;
end;

class function TBasite.ClassParent: TBasiteClass;
begin
  if Self = TBasite then
    Result := nil
  else
    Result := TBasiteClass(inherited ClassParent);
end;

function TBasite.ClassType: TBasiteClass;
begin
  Result := TBasiteClass(inherited ClassType);
end;

procedure TBasite.Clear;
begin
  fPresent := 0;
  fPresentMore := nil;
  if fChildOrder <> nil then
    fChildOrder.Clear; // first: the lists' clearing below finds nothing to drop

  for var propertyInfo: TProperty in Meta.Properties do
    case propertyInfo.PropertyType of
      ptBasiteList:
        if TPropertyBasiteList(propertyInfo).ObjectPointer(Self)^ <> nil then
          TPropertyBasiteList(propertyInfo).ObjectPointer(Self).Clear;
      ptBasite: // nil - not pre-created (AutoInitMaxDepth) and not read
        if TPropertyBasite(propertyInfo).ObjectPointer(Self)^ <> nil then
          TPropertyBasite(propertyInfo).ObjectPointer(Self).Clear;
      ptData:
        TPropertyData(propertyInfo).SetDefaultValue(Self);
      ptDataList:
        TPropertyDataList(propertyInfo).ClearList(Self);
    end;
end;

procedure TBasite.Assign(aSource: TPersistent);
begin
  if aSource = Self then
    Exit;
  var common: TMetaBasite := nil;
  if aSource is TBasite then
    if InheritsFrom(aSource.ClassType) then
      common := TBasite(aSource).Meta
    else if aSource.InheritsFrom(ClassType) then
      common := Meta;
  if common = nil then
  begin
    inherited; // EConvertError
    Exit;
  end;
  Clear;
  CopyFrom(TBasite(aSource), common);
end;

function TBasite.Clone: TBasite;
begin
  Result := ClassType.Create;
  try
    Result.CopyFrom(Self, Meta);
  except
    Result.Free;
    raise;
  end;
end;

function TBasite.Clone<T>: T;
begin
  if not (Self is T) then
    raise EInvalidCast.CreateFmt('%s is not a %s', [ClassName, T.ClassName]);
  Result := T(Clone);
end;

function TBasite.SameAs(aOther: TBasite): boolean;
begin
  if aOther = Self then
    Exit(True);
  if (aOther = nil) or (aOther.ClassType <> ClassType) then
    Exit(False);
  for var propertyInfo: TProperty in Meta.Properties do
  begin
    var present: boolean := IsPresent(propertyInfo);
    if (present <> aOther.IsPresent(propertyInfo)) or (present and not SameProperty(aOther, propertyInfo)) then
      Exit(False);
  end;
  Result := SameChildOrder(aOther);
end;

function TBasite.SameChildOrder(aOther: TBasite): boolean;
begin
  var count: integer := 0;
  if fChildOrder <> nil then
    count := fChildOrder.Count;
  var otherCount: integer := 0;
  if aOther.fChildOrder <> nil then
    otherCount := aOther.fChildOrder.Count;
  if count <> otherCount then
    Exit(False);
  for var i := 0 to count - 1 do
  begin
    var item: TBasiteOrderItem := fChildOrder[i];
    var other: TBasiteOrderItem := aOther.fChildOrder[i];
    if (item.Child <> other.Child) or (item.Format <> other.Format) or (item.Text <> other.Text) or
      ((item.Element = nil) <> (other.Element = nil)) then
      Exit(False);
    if item.Element = nil then
    begin
      if item.Index <> other.Index then
        Exit(False);
    end
    else
    begin // an object no longer held is not written: two such are alike, and neither is followed
      var held: boolean := ChildHeld(item);
      if (held <> aOther.ChildHeld(other)) or (held and not item.Element.SameAs(other.Element)) then
        Exit(False);
    end;
  end;
  Result := True;
end;

function TBasite.SameProperty(aOther: TBasite; aProperty: TProperty): boolean;
begin
  case aProperty.PropertyType of
    ptData:
      Result := TPropertyData(aProperty).SameValue(Self, aOther);
    ptBasite:
      begin
        var mine: TBasite := TPropertyBasite(aProperty).ObjectPointer(Self)^;
        var other: TBasite := TPropertyBasite(aProperty).ObjectPointer(aOther)^;
        if (mine = nil) or (other = nil) then
          Result := mine = other
        else
          Result := mine.SameAs(other);
      end;
    ptBasiteList:
      begin
        var mine: TBasiteList := TPropertyBasiteList(aProperty).ObjectPointer(Self)^;
        var other: TBasiteList := TPropertyBasiteList(aProperty).ObjectPointer(aOther)^;
        if (mine = nil) or (other = nil) then // a list not created is empty
          Exit(((mine = nil) or (mine.Count = 0)) and ((other = nil) or (other.Count = 0)));
        if mine.Count <> other.Count then
          Exit(False);
        for var i := 0 to mine.Count - 1 do
          if not mine[i].SameAs(other[i]) then
            Exit(False);
        Result := True;
      end;
    ptDataList:
      Result := TPropertyDataList(aProperty).SameItems(Self, aOther);
  else
    Result := True;
  end;
end;

function TBasite.ContentHash: integer;
var
  parts: array[0 .. 1] of integer; // not an inline var: Delphi 10.3 takes no structured type there
begin
  var hashedClass: TClass := ClassType;
  Result := THashBobJenkins.GetHashValue(hashedClass, SizeOf(hashedClass));
  for var propertyInfo: TProperty in Meta.Properties do
    if IsPresent(propertyInfo) then
    begin
      parts[0] := propertyInfo.fIndex;
      parts[1] := PropertyHash(propertyInfo);
      Result := THashBobJenkins.GetHashValue(parts, SizeOf(parts), Result);
    end;
end;

function TBasite.PropertyHash(aProperty: TProperty): integer;
begin
  Result := 0;
  case aProperty.PropertyType of
    ptData:
      Result := TPropertyData(aProperty).ValueHash(Self);
    ptBasite:
      if TPropertyBasite(aProperty).ObjectPointer(Self)^ <> nil then
        Result := TPropertyBasite(aProperty).ObjectPointer(Self)^.ContentHash;
    ptBasiteList:
      if TPropertyBasiteList(aProperty).ObjectPointer(Self)^ <> nil then
        for var item: TBasite in TPropertyBasiteList(aProperty).ObjectPointer(Self)^ do
        begin
          var itemHash: integer := item.ContentHash;
          Result := THashBobJenkins.GetHashValue(itemHash, SizeOf(itemHash), Result);
        end;
    ptDataList:
      Result := TPropertyDataList(aProperty).ItemsHash(Self);
  end;
end;

class function TBasite.ContentComparer<T>: IEqualityComparer<T>;
begin
  Result := TEqualityComparer<T>.Construct(
    function(const aLeft, aRight: T): boolean
    begin
      Result := (TObject(aLeft) = TObject(aRight)) or ((TObject(aLeft) <> nil) and aLeft.SameAs(aRight));
    end,
    function(const aValue: T): integer
    begin
      if TObject(aValue) = nil then
        Result := 0
      else
        Result := aValue.ContentHash;
    end);
end;

procedure TBasite.CopyFrom(aSource: TBasite; aCommon: TMetaBasite);
begin
  for var propertyInfo: TProperty in aCommon.Properties do
  begin
    case propertyInfo.PropertyType of
      ptData:
        TPropertyData(propertyInfo).CopyValue(aSource, Self);
      ptBasite:
        begin
          var source: TBasite := TPropertyBasite(propertyInfo).ObjectPointer(aSource)^;
          var target: PBasite := TPropertyBasite(propertyInfo).ObjectPointer(Self);
          // nil: lazy, or not pre-created - stays so; another class: xsi:type
          if source <> nil then
            if (target^ <> nil) and (target^.ClassType = source.ClassType) then
              target^.CopyFrom(source, source.Meta)
            else
            begin
              FreeAndNil(target^);
              target^ := source.Clone;
            end;
        end;
      ptBasiteList:
        begin
          var source: TBasiteList := TPropertyBasiteList(propertyInfo).ObjectPointer(aSource)^;
          if (source <> nil) and (source.Count > 0) then
          begin
            var target: PBasiteList := TPropertyBasiteList(propertyInfo).ObjectPointer(Self);
            if target^ = nil then
              target^ := TPropertyBasiteList(propertyInfo).Meta.CreateList(Self);
            target^.Capacity := target^.Count + source.Count;
            for var item: TBasite in source do
              target^.Add(item.Clone);
          end;
        end;
      ptDataList:
        TPropertyDataList(propertyInfo).CopyList(aSource, Self);
    end;
    if aSource.GetPresentBit(propertyInfo.fIndex) then
      SetPresentBit(propertyInfo.fIndex, True);
  end;
  if (aSource.fChildOrder <> nil) and (aSource.fChildOrder.Count > 0) then
    CopyChildOrder(aSource, aCommon);
end;

procedure TBasite.CopyChildOrder(aSource: TBasite; aCommon: TMetaBasite);
begin
  // the source's children -> this object's, which the properties' copy made in the same order
  var children: TDictionary<TBasite, TBasite> := TDictionary<TBasite, TBasite>.Create(AddressComparer);
  try
    for var propertyInfo: TProperty in aCommon.Properties do
      case propertyInfo.PropertyType of
        ptBasite:
          begin
            var child: TBasite := TPropertyBasite(propertyInfo).ObjectPointer(aSource)^;
            if child <> nil then
              children.AddOrSetValue(child, TPropertyBasite(propertyInfo).ObjectPointer(Self)^);
          end;
        ptBasiteList:
          begin
            var list: TBasiteList := TPropertyBasiteList(propertyInfo).ObjectPointer(aSource)^;
            if list <> nil then
            begin
              var copies: TBasiteList := TPropertyBasiteList(propertyInfo).ObjectPointer(Self)^;
              var first: integer := copies.Count - list.Count; // the copies came last
              for var i := 0 to list.Count - 1 do
                children.AddOrSetValue(list[i], copies[first + i]);
            end;
          end;
      end;

    var order: TList<TBasiteOrderItem> := ChildOrder(True);
    order.Capacity := order.Count + aSource.fChildOrder.Count;
    for var item: TBasiteOrderItem in aSource.fChildOrder do
    begin
      var copy: TBasiteOrderItem := item;
      if item.Child = nil then
      begin
        if not CopyOrderItem(aSource, copy) then
          Continue;
      end
      else if not Meta.Counterpart(item.Child, copy.Child) or
        ((item.Element <> nil) and not children.TryGetValue(item.Element, copy.Element)) then
        Continue;
      order.Add(copy);
    end;
  finally
    children.Free;
  end;
end;

function TBasite.CopyOrderItem(aSource: TBasite; var aItem: TBasiteOrderItem): boolean;
begin
  Result := aItem.Element = nil;
end;

function TBasite.ChildOrder(aCreate: boolean): TList<TBasiteOrderItem>;
begin
  if (fChildOrder = nil) and aCreate then
    fChildOrder := TList<TBasiteOrderItem>.Create;
  Result := fChildOrder;
end;

function TBasite.ChildHeld(const aItem: TBasiteOrderItem): boolean;
begin
  // a list's or xs:any's child leaves the order with its list (Notify), so only a single object can be stale
  Result := (aItem.Element = nil) or (aItem.Child = nil) or (aItem.Child.PropertyType <> ptBasite) or
    (TPropertyBasite(aItem.Child).ObjectPointer(Self)^ = aItem.Element);
end;

procedure TBasite.DropFromChildOrder(aProperty: TProperty);
begin
  if fChildOrder <> nil then
    for var i := fChildOrder.Count - 1 downto 0 do
      if fChildOrder[i].Child = aProperty then
        fChildOrder.Delete(i);
end;

constructor TBasite.CreateNested(aBreadcrumbs: TSummaryDictionary<TMetaBasite>);
begin
  CreateProperties(aBreadcrumbs);

  Initialize;
end;

// aBreadcrumbs nil: made on the first object created with its parent (most classes have none: their objects are lazy)
procedure TBasite.CreateProperties(var aBreadcrumbs: TSummaryDictionary<TMetaBasite>);
begin
  for var propertyInfo in Meta.Properties do
    case propertyInfo.PropertyType of
      ptBasite:
        begin
          var propertyBasite: TPropertyBasite := TPropertyBasite(propertyInfo);
          if propertyBasite.fLazy and not propertyBasite.fRequired then // a required one is always written, so it needs its object
            Continue;
          if aBreadcrumbs = nil then
            aBreadcrumbs := TSummaryDictionary<TMetaBasite>.Create(Meta);
          if aBreadcrumbs.Increase(propertyBasite.Meta) <= fAutoInitMaxDepth then
            propertyBasite.ObjectPointer(Self)^ := propertyBasite.Meta.ClassItself.CreateNested(aBreadcrumbs);
          aBreadcrumbs.Decrease(propertyBasite.Meta);
        end;
      ptBasiteList:
        begin
          var propertyBasiteList: TPropertyBasiteList := TPropertyBasiteList(propertyInfo);
          if not propertyBasiteList.fLazy then
            propertyBasiteList.ObjectPointer(Self)^ := propertyBasiteList.Meta.CreateList(Self);
        end;
      ptDataList:
        if not propertyInfo.fLazy then
          TPropertyDataList(propertyInfo).CreateList(Self);
      ptData:
        TPropertyData(propertyInfo).SetDefaultValue(Self);
    end;
end;

class constructor TBasite.Create;
begin
  fAutoInitMaxDepth := cAutoInitMaxDepthMin;
end;

constructor TBasite.Create;
begin
  var breadcrumbs: TSummaryDictionary<TMetaBasite> := nil;
  CreateProperties(breadcrumbs);
  breadcrumbs.Free;

  Initialize;
end;

procedure TBasite.Deinitialize;
begin
end;

procedure TBasite.ChildRemoved(aChild: TBasite);
begin
  if fChildOrder <> nil then
    for var i := fChildOrder.Count - 1 downto 0 do
      if fChildOrder[i].Element = aChild then
        fChildOrder.Delete(i);
end;

// one pass for a whole list: clearing a long one stays linear
procedure TBasite.ChildrenRemoved(aList: TObject);
begin
  if (fChildOrder = nil) or (fChildOrder.Count = 0) then
    Exit;
  var leaving: TDictionary<TBasite, boolean> := TDictionary<TBasite, boolean>.Create(AddressComparer);
  try
    var list: TBasiteList := TBasiteList(aList);
    for var n: TBasiteIndex := 0 to list.fCore.fCount - 1 do
      if not TBasiteListCore.IsMark(list.fCore.fItems[n]) then
        leaving.AddOrSetValue(TBasite(list.fCore.fItems[n]), True);
    var kept: integer := 0;
    for var i := 0 to fChildOrder.Count - 1 do
      if (fChildOrder[i].Element = nil) or not leaving.ContainsKey(fChildOrder[i].Element) then
      begin
        if kept < i then
          fChildOrder[kept] := fChildOrder[i];
        Inc(kept);
      end;
    fChildOrder.Count := kept;
  finally
    leaving.Free;
  end;
end;

destructor TBasite.Destroy;
begin
  Deinitialize;

  for var propertyInfo in Meta.Properties do
    if propertyInfo.PropertyType in [ptBasite, ptBasiteList, ptDataList] then
      PObject(propertyInfo.DataPointer(Self))^.Free;
  fChildOrder.Free;
  inherited;
end;

class procedure TBasite.SetAutoInitMaxDepth(aValue: cardinal);
begin
  if aValue < cAutoInitMaxDepthMin then
    fAutoInitMaxDepth := cAutoInitMaxDepthMin
  else if aValue > cAutoInitMaxDepthMax then
    fAutoInitMaxDepth := cAutoInitMaxDepthMax
  else
    fAutoInitMaxDepth := aValue;
end;

class function TBasite.Meta: TMetaBasite;
begin
  Result := TMetaBasite(Pointer(NativeInt(Self) + vmtAutoTable)^);
  if Result = nil then
    Result := TMetaBank.RegisterClass(Self);
end;

procedure TBasite.Initialize;
begin
end;

function TBasite.GetPresentBit(aIndex: integer): boolean;
begin
  if aIndex < 64 then
    Result := fPresent and (UInt64(1) shl aIndex) <> 0
  else if (aIndex shr 6) - 1 < Length(fPresentMore) then
    Result := fPresentMore[(aIndex shr 6) - 1] and (UInt64(1) shl (aIndex and 63)) <> 0
  else
    Result := False;
end;

procedure TBasite.SetPresentBit(aIndex: integer; aPresent: boolean);
begin
  if aIndex < 64 then
  begin
    if aPresent then
      fPresent := fPresent or (UInt64(1) shl aIndex)
    else
      fPresent := fPresent and not (UInt64(1) shl aIndex);
    Exit;
  end;

  var word: integer := (aIndex shr 6) - 1;
  if word >= Length(fPresentMore) then
  begin
    if not aPresent then
      Exit;
    SetLength(fPresentMore, word + 1); // new words are zero
  end;

  if aPresent then
    fPresentMore[word] := fPresentMore[word] or (UInt64(1) shl (aIndex and 63))
  else
    fPresentMore[word] := fPresentMore[word] and not (UInt64(1) shl (aIndex and 63));
end;

// the property whose field is at aField in this object (a nested object's field is not in this one's memory)
function TBasite.FindProperty(aField: Pointer; out aProperty: TProperty): boolean;
begin
  var offset: NativeInt := NativeInt(aField) - NativeInt(Self);
  if (offset <= 0) or (offset >= InstanceSize) then
    Exit(False);

  for var propertyInfo: TProperty in Meta.Properties do
    if (NativeInt(propertyInfo.fFieldOffset) = offset) and (propertyInfo.PropertyType <> ptNotSupported) then
    begin
      aProperty := propertyInfo;
      Exit(True);
    end;
  Result := False;
end;

// the name in the code too: a UBL member's key is priceList, the property PriceList
function TBasite.FindProperty(const aName: string; out aProperty: TProperty): boolean;
begin
  Result := Meta.Properties.Get(aName, aProperty) or Meta.Properties.GetByCodeName(aName, aProperty);
end;

function TBasite.GetPresent(aField: Pointer): boolean;
begin
  var propertyInfo: TProperty;
  Result := FindProperty(aField, propertyInfo) and IsPresent(propertyInfo);
end;

function TBasite.IsPresent(const aName: string): boolean;
begin
  var propertyInfo: TProperty;
  Result := FindProperty(aName, propertyInfo) and IsPresent(propertyInfo);
end;

function TBasite.IsPresent(aProperty: TProperty): boolean;
begin
  if GetPresentBit(aProperty.fIndex) then
    Exit(True);

  case aProperty.PropertyType of
    ptData:
      Result := not TPropertyData(aProperty).ValueIsDefault(Self);
    ptBasite:
      begin
        var propertyObject: TBasite := TPropertyBasite(aProperty).ObjectPointer(Self)^;
        Result := (propertyObject <> nil) and propertyObject.HasContent;
      end;
    ptBasiteList:
      begin
        var propertyList: TBasiteList := TPropertyBasiteList(aProperty).ObjectPointer(Self)^;
        Result := (propertyList <> nil) and (propertyList.Count > 0);
      end;
    ptDataList:
      Result := TPropertyDataList(aProperty).Count(Self) > 0;
  else
    Result := False;
  end;
end;

function TBasite.SetPresent(aField: Pointer): boolean;
begin
  var propertyInfo: TProperty;
  Result := FindProperty(aField, propertyInfo) and SetPresent(propertyInfo);
end;

function TBasite.SetPresent(const aName: string): boolean;
begin
  var propertyInfo: TProperty;
  Result := FindProperty(aName, propertyInfo) and SetPresent(propertyInfo);
end;

function TBasite.SetPresent(aProperty: TProperty): boolean;
begin
  Result := aProperty <> nil;
  if not Result then
    Exit;

  // the writer writes an object, so one not created yet comes into being here
  if (aProperty.PropertyType = ptBasite) and (TPropertyBasite(aProperty).ObjectPointer(Self)^ = nil) then
    TPropertyBasite(aProperty).ObjectPointer(Self)^ := TPropertyBasite(aProperty).Meta.ClassItself.Create;
  SetPresentBit(aProperty.fIndex, True);
end;

function TBasite.Clear(aField: Pointer): boolean;
begin
  var propertyInfo: TProperty;
  Result := FindProperty(aField, propertyInfo) and Clear(propertyInfo);
end;

function TBasite.Clear(const aName: string): boolean;
begin
  var propertyInfo: TProperty;
  Result := FindProperty(aName, propertyInfo) and Clear(propertyInfo);
end;

function TBasite.Clear(aProperty: TProperty): boolean;
begin
  Result := aProperty <> nil;
  if not Result then
    Exit;

  case aProperty.PropertyType of
    ptData:
      TPropertyData(aProperty).SetDefaultValue(Self);
    ptBasite:
      if TPropertyBasite(aProperty).ObjectPointer(Self)^ <> nil then
        TPropertyBasite(aProperty).ObjectPointer(Self).Clear;
    ptBasiteList:
      if TPropertyBasiteList(aProperty).ObjectPointer(Self)^ <> nil then
        TPropertyBasiteList(aProperty).ObjectPointer(Self).Clear;
    ptDataList:
      TPropertyDataList(aProperty).ClearList(Self);
  end;
  SetPresentBit(aProperty.fIndex, False);
  DropFromChildOrder(aProperty);
end;

function TBasite.ChosenProperty(const aGroup: string): TProperty;
begin
  Result := nil;
  var group: string := aGroup;
  for var propertyInfo: TProperty in Meta.Properties do
  begin
    if propertyInfo.fChoice.IsEmpty then
      Continue;
    if group.IsEmpty then
      group := propertyInfo.fChoice
    else if propertyInfo.fChoice <> group then
      if aGroup.IsEmpty then
        Exit(nil) // several choices - which one is not said
      else
        Continue;
    if (Result = nil) and IsPresent(propertyInfo) then
    begin
      Result := propertyInfo;
      if not aGroup.IsEmpty then
        Exit;
    end;
  end;
end;

function TBasite.Chosen(const aGroup: string): TBasite;
begin
  var propertyInfo: TProperty := ChosenProperty(aGroup);
  if (propertyInfo <> nil) and (propertyInfo.PropertyType = ptBasite) then
    Result := TPropertyBasite(propertyInfo).ObjectPointer(Self)^
  else
    Result := nil;
end;

function TBasite.Lazy(var aField; aClass: TBasiteClass): TBasite;
begin
  Result := TBasite(aField);
  if Result <> nil then
    Exit;

  // two threads reading may both get here: the first one's object stays
  var created: TBasite := aClass.Create;
  Result := TBasite(AtomicCmpExchange(Pointer(aField), Pointer(created), nil));
  if Result = nil then
    Result := created
  else
    created.Free;
end;

function TBasite.HasContent: boolean;
begin
  for var propertyInfo: TProperty in Meta.Properties do
    if IsPresent(propertyInfo) then
      Exit(True);
  Result := False;
end;

function TBasite.IsEmptyOrDefault: boolean;
begin
  Result := True;

  for var propertyInfo in Meta.Properties do
  begin
    case propertyInfo.PropertyType of
      ptData:
        Result := TPropertyData(propertyInfo).ValueIsDefault(Self);
      ptBasite:
        if TPropertyBasite(propertyInfo).ObjectPointer(Self)^ <> nil then
          Result := TPropertyBasite(propertyInfo).ObjectPointer(Self).IsEmptyOrDefault;
      ptBasiteList:
        if TPropertyBasiteList(propertyInfo).ObjectPointer(Self)^ <> nil then
          Result := TPropertyBasiteList(propertyInfo).ObjectPointer(Self).Count = 0;
      ptDataList:
        Result := TPropertyDataList(propertyInfo).Count(Self) = 0;
    end;
    if not Result then
      Exit;
  end;
end;

{ TBasiteListCore }

class procedure TBasiteListCore.RangeError;
begin
  raise EArgumentOutOfRangeException.CreateRes(@SArgumentOutOfRange);
end;

class function TBasiteListCore.IsMark(aItem: Pointer): boolean;
begin
  Result := NativeUInt(aItem) and 1 <> 0;
end;

procedure TBasiteListCore.CheckIndex(aIndex: TBasiteIndex);
begin
  if NativeUInt(aIndex) >= NativeUInt(fCount) then
    RangeError;
end;

procedure TBasiteListCore.SetCapacity(aValue: TBasiteIndex);
begin
  if aValue < 0 then
    RangeError;
  while fCount > aValue do
    Drop(fCount - 1);
  SetLength(fItems, aValue);
end;

procedure TBasiteListCore.Insert(aIndex: TBasiteIndex; aItem: Pointer);
begin
  if NativeUInt(aIndex) > NativeUInt(fCount) then
    RangeError;
  var capacity: TBasiteIndex := Length(fItems);
  if fCount = capacity then
  begin
    // the RTL's steps
    if capacity > 64 then
      capacity := capacity + capacity div 2
    else if capacity > 8 then
      capacity := capacity + 16
    else
      capacity := capacity + 4;
    SetLength(fItems, capacity);
  end;
  if aIndex < fCount then
    Move(fItems[aIndex], fItems[aIndex + 1], (fCount - aIndex) * SizeOf(Pointer));
  fItems[aIndex] := aItem;
  Inc(fCount);
end;

function TBasiteListCore.Take(aIndex: TBasiteIndex): Pointer;
begin
  CheckIndex(aIndex);
  Result := fItems[aIndex];
  Dec(fCount);
  if aIndex < fCount then
    Move(fItems[aIndex + 1], fItems[aIndex], (fCount - aIndex) * SizeOf(Pointer));
  fItems[fCount] := nil;
  if (fOwner <> nil) and not IsMark(Result) then
    fOwner.ChildRemoved(TBasite(Result));
end;

procedure TBasiteListCore.Drop(aIndex: TBasiteIndex);
begin
  var item: Pointer := Take(aIndex);
  if not IsMark(item) then
    TObject(item).Free;
end;

procedure TBasiteListCore.Put(aIndex: TBasiteIndex; aItem: Pointer);
begin
  CheckIndex(aIndex);
  var old: Pointer := fItems[aIndex];
  if old = aItem then
    Exit;
  fItems[aIndex] := aItem;
  if IsMark(old) then
    Exit;
  if fOwner <> nil then
    fOwner.ChildRemoved(TBasite(old));
  TObject(old).Free;
end;

function TBasiteListCore.IndexOf(aItem: Pointer): TBasiteIndex;
begin
  for Result := 0 to fCount - 1 do
    if fItems[Result] = aItem then
      Exit;
  Result := -1;
end;

procedure TBasiteListCore.Exchange(aIndex, aOther: TBasiteIndex);
begin
  CheckIndex(aIndex);
  CheckIndex(aOther);
  var item: Pointer := fItems[aIndex];
  fItems[aIndex] := fItems[aOther];
  fItems[aOther] := item;
end;

procedure TBasiteListCore.Clear(aList: TObject);
var
  items: TArray<Pointer>;
begin
  if fCount = 0 then
  begin
    fItems := nil;
    Exit;
  end;
  if fOwner <> nil then
    fOwner.ChildrenRemoved(aList);
  // empty before the items go: a destructor that looks back finds no dead item
  items := fItems;
  var count: TBasiteIndex := fCount;
  fItems := nil;
  fCount := 0;
  for var i: TBasiteIndex := 0 to count - 1 do
    if not IsMark(items[i]) then
      TObject(items[i]).Free;
end;

function TBasiteListCore.Read(aList: TObject; aIndex: TBasiteIndex): Pointer;
begin
  // every list class has the question in the same place of its class table
  Result := TBasiteList(aList).ReadItem(NativeUInt(fItems[aIndex]) shr 1);
  fItems[aIndex] := Result;
end;

procedure TBasiteListCore.ReadRange(aList: TObject; aIndex, aCount: TBasiteIndex);
begin
  for var i: TBasiteIndex := aIndex to aIndex + aCount - 1 do
    if IsMark(fItems[i]) then
      Read(aList, i);
end;

{ TBasiteList<T>.TEnumerator }

constructor TBasiteList<T>.TEnumerator.Create(aList: TBasiteList<T>);
begin
  inherited Create;
  fList := aList;
  fIndex := -1;
end;

function TBasiteList<T>.TEnumerator.GetCurrent: T;
begin
  Result := fList.GetItem(fIndex);
end;

function TBasiteList<T>.TEnumerator.MoveNext: boolean;
begin
  Inc(fIndex);
  Result := fIndex < fList.fCore.fCount;
end;

function TBasiteList<T>.TEnumerator.DoGetCurrent: T;
begin
  Result := GetCurrent;
end;

function TBasiteList<T>.TEnumerator.DoMoveNext: boolean;
begin
  Result := MoveNext;
end;

{ TBasiteList<T> }

constructor TBasiteList<T>.Create;
begin
  inherited Create;
end;

destructor TBasiteList<T>.Destroy;
begin
  fCore.fOwner := nil; // the owner is going: nothing to tell
  fCore.Clear(Self);
  inherited;
end;

function TBasiteList<T>.DoGetEnumerator: TEnumerator<T>;
begin
  Result := TEnumerator.Create(Self);
end;

function TBasiteList<T>.GetEnumerator: TEnumerator;
begin
  Result := TEnumerator.Create(Self);
end;

function TBasiteList<T>.GetCapacity: TBasiteIndex;
begin
  Result := Length(fCore.fItems);
end;

procedure TBasiteList<T>.SetCapacity(aValue: TBasiteIndex);
begin
  fCore.SetCapacity(aValue);
end;

function TBasiteList<T>.GetItem(aIndex: TBasiteIndex): T;
begin
  fCore.CheckIndex(aIndex);
  Result := T(fCore.fItems[aIndex]);
  if TBasiteListCore.IsMark(Pointer(Result)) then
    Result := T(fCore.Read(Self, aIndex));
end;

function TBasiteList<T>.AddUnread(aMark: NativeUInt): TBasiteIndex;
begin
  // one bit is the mark's own
  if aMark > High(NativeUInt) shr 1 then
    TBasiteListCore.RangeError;
  Result := fCore.fCount;
  fCore.Insert(Result, Pointer(aMark shl 1 or 1));
end;

function TBasiteList<T>.IsUnread(aIndex: TBasiteIndex): boolean;
begin
  fCore.CheckIndex(aIndex);
  Result := TBasiteListCore.IsMark(fCore.fItems[aIndex]);
end;

function TBasiteList<T>.IsUnread(aIndex: TBasiteIndex; out aMark: NativeUInt): boolean;
begin
  fCore.CheckIndex(aIndex);
  aMark := NativeUInt(fCore.fItems[aIndex]);
  Result := aMark and 1 <> 0;
  aMark := aMark shr 1;
end;

function TBasiteList<T>.ReadItem(aMark: NativeUInt): TBasite;
begin
  raise EInvalidOpException.CreateFmt('%s cannot make an unread item', [ClassName]);
end;

procedure TBasiteList<T>.ReadAll;
begin
  fCore.ReadRange(Self, 0, fCore.fCount);
end;

procedure TBasiteList<T>.SetItem(aIndex: TBasiteIndex; const aValue: T);
begin
  fCore.Put(aIndex, Pointer(aValue));
end;

function TBasiteList<T>.IsEmpty: boolean;
begin
  Result := Count = 0;
end;

function TBasiteList<T>.Add(const aValue: T): TBasiteIndex;
begin
  Result := fCore.fCount;
  fCore.Insert(Result, Pointer(aValue));
end;

procedure TBasiteList<T>.AddRange(const aCollection: TEnumerable<T>);
begin
  // its items as an array first: the collection may be this list
  for var item: T in aCollection.ToArray do
    Add(item);
end;

procedure TBasiteList<T>.Insert(aIndex: TBasiteIndex; const aValue: T);
begin
  fCore.Insert(aIndex, Pointer(aValue));
end;

procedure TBasiteList<T>.Delete(aIndex: TBasiteIndex);
begin
  fCore.Drop(aIndex);
end;

function TBasiteList<T>.Remove(const aValue: T): TBasiteIndex;
begin
  Result := fCore.IndexOf(Pointer(aValue));
  if Result >= 0 then
    fCore.Drop(Result);
end;

function TBasiteList<T>.Extract(const aValue: T): T;
begin
  var index: TBasiteIndex := fCore.IndexOf(Pointer(aValue));
  if index < 0 then
    Exit(nil);
  Result := T(fCore.Take(index));
end;

procedure TBasiteList<T>.Exchange(aIndex, aOther: TBasiteIndex);
begin
  fCore.Exchange(aIndex, aOther);
end;

procedure TBasiteList<T>.Clear;
begin
  fCore.Clear(Self);
end;

function TBasiteList<T>.First: T;
begin
  Result := GetItem(0);
end;

function TBasiteList<T>.Last: T;
begin
  Result := GetItem(fCore.fCount - 1);
end;

function TBasiteList<T>.IndexOf(const aValue: T): TBasiteIndex;
begin
  Result := fCore.IndexOf(Pointer(aValue));
end;

function TBasiteList<T>.Contains(const aValue: T): boolean;
begin
  Result := fCore.IndexOf(Pointer(aValue)) >= 0;
end;

function TBasiteList<T>.ToArray: TArray<T>;
begin
  ReadAll;
  SetLength(Result, fCore.fCount);
  for var i: TBasiteIndex := 0 to fCore.fCount - 1 do
    Result[i] := T(fCore.fItems[i]);
end;

procedure TBasiteList<T>.Sort(const aComparer: IComparer<T>);
begin
  Sort(aComparer, 0, fCore.fCount);
end;

procedure TBasiteList<T>.Sort(const aComparer: IComparer<T>; aIndex, aCount: TBasiteIndex);
begin
  if (aIndex < 0) or (aCount < 0) or (aIndex > fCore.fCount - aCount) then
    TBasiteListCore.RangeError;
  if aCount > 1 then
  begin
    fCore.ReadRange(Self, aIndex, aCount);
    TArray.Sort<T>(TArray<T>(fCore.fItems), aComparer, aIndex, aCount);
  end;
end;

class function TBasiteList<T>.Meta: TMetaBasiteList;
begin
  Result := TMetaBasiteList(Pointer(NativeInt(Self) + vmtAutoTable)^);
  if Result = nil then
    Result := TMetaBank.RegisterList(Self);
end;

{ TBasiteValueList<T> }

class function TBasiteValueList<T>.Access: TBasiteValueListAccess;
begin
  Result.ItemType := TypeInfo(T);
  Result.New := DoNew;
  Result.Count := DoCount;
  Result.Item := DoItem;
  Result.Add := DoAdd;
  Result.Delete := DoDelete;
  Result.Clear := DoClear;
  Result.AddAll := DoAddAll;
  Result.Equal := DoEqual;
  Result.Hash := DoHash;
end;

class function TBasiteValueList<T>.DoEqual(aList, aOther: TObject): boolean;
begin
  var list: TBasiteValueList<T> := TBasiteValueList<T>(aList);
  var other: TBasiteValueList<T> := TBasiteValueList<T>(aOther);
  if list.Count <> other.Count then
    Exit(False);
  var comparer: IEqualityComparer<T> := TEqualityComparer<T>.Default;
  for var i := 0 to list.Count - 1 do
    if not comparer.Equals(list[i], other[i]) then
      Exit(False);
  Result := True;
end;

class function TBasiteValueList<T>.DoHash(aList: TObject): integer;
begin
  var comparer: IEqualityComparer<T> := TEqualityComparer<T>.Default;
  Result := TBasiteValueList<T>(aList).Count;
  for var item: T in TBasiteValueList<T>(aList) do
  begin
    var itemHash: integer := comparer.GetHashCode(item);
    Result := THashBobJenkins.GetHashValue(itemHash, SizeOf(itemHash), Result);
  end;
end;

class procedure TBasiteValueList<T>.DoAddAll(aTarget, aSource: TObject);
begin
  TBasiteValueList<T>(aTarget).AddRange(TBasiteValueList<T>(aSource));
end;

class function TBasiteValueList<T>.DoAdd(aList: TObject): Pointer;
begin
  var list: TBasiteValueList<T> := TBasiteValueList<T>(aList);
  list.Add(Default(T));
  Result := DoItem(aList, list.Count - 1);
end;

class procedure TBasiteValueList<T>.DoDelete(aList: TObject; aIndex: integer);
begin
  TBasiteValueList<T>(aList).Delete(aIndex);
end;

class procedure TBasiteValueList<T>.DoClear(aList: TObject);
begin
  TBasiteValueList<T>(aList).Clear;
end;

class function TBasiteValueList<T>.DoCount(aList: TObject): integer;
begin
  Result := TBasiteValueList<T>(aList).Count;
end;

class function TBasiteValueList<T>.DoItem(aList: TObject; aIndex: integer): Pointer;
begin
  var items: TArray<T> := TBasiteValueList<T>(aList).List; // the list's own array: its item stays where it is
  Result := @items[aIndex];
end;

class function TBasiteValueList<T>.DoNew(aClass: TClass): TObject;
begin
  // a class of a generic type is refused (E2021): TList<T>'s Create runs on a new instance of the generated class
  Result := aClass.NewInstance;
  try
    TBasiteValueList<T>(Result).Create;
    Result.AfterConstruction;
  except
    Result.Free;
    raise;
  end;
end;

{ TProperty }

constructor TProperty.Create(aParentMeta: TMetaBasite; aProperty: TRttiProperty; aIsInherited: boolean; aNaming: TNaming);
begin
  for var attribute: TCustomAttribute in aProperty.GetAttributes do
    if (attribute.ClassType = TNameAttribute) and fName.IsEmpty then
      fName := TNameAttribute(attribute).CustomName
    else if attribute.ClassType = TRequiredAttribute then
      fRequired := True
    else if attribute.ClassType = TChoiceAttribute then
      fChoice := TChoiceAttribute(attribute).Group;
  if fName.IsEmpty then
    fName := TUtility.FromPascalCase(aProperty.Name, aNaming);

  fParentMeta := aParentMeta;
  fRttiProperty := aProperty;
  fIsInherited := aIsInherited;

  fExtensions := TObjectList<TPropertyExtension>.Create;

  fGetterAddress := TRttiInstanceProperty(fRttiProperty).PropInfo.GetProc;
  fGetterIsField := (IntPtr(fGetterAddress) and PROPSLOT_MASK) = PROPSLOT_FIELD;

  fSetterAddress := TRttiInstanceProperty(fRttiProperty).PropInfo.SetProc;
  fSetterIsField := (fSetterAddress <> nil) and ((IntPtr(fSetterAddress) and PROPSLOT_MASK) = PROPSLOT_FIELD);

  if (fPropertyType in [ptBasite, ptBasiteList, ptDataList]) and not fGetterIsField then
  begin
    // a lazy object: the runtime uses its field (f + the name; a trailing _ where that is another member), never the getter
    fLazy := True;
    var field: TRttiField := aProperty.Parent.GetField('f' + aProperty.Name);
    if field = nil then
      field := aProperty.Parent.GetField('f' + aProperty.Name + '_');
    if (field = nil) or (field.FieldType = nil) or (field.FieldType.Handle <> aProperty.PropertyType.Handle) then
      raise ENotSupportedException.CreateFmt('%s.%s: a property with a getter needs the field f%s of its type',
        [aProperty.Parent.Name, aProperty.Name, aProperty.Name]);
    fFieldOffset := field.Offset;
  end
  else if (fPropertyType in [ptBasite, ptBasiteList, ptDataList]) or ((fPropertyType = ptData) and fGetterIsField) then
    fFieldOffset := NativeInt(fGetterAddress) and $00FFFFFF
  else if (fPropertyType = ptData) and fSetterIsField then
    fFieldOffset := NativeInt(fSetterAddress) and $00FFFFFF;
end;

function TProperty.DataPointer(aObject: TBasite): Pointer;
begin
  if fFieldOffset > 0 then
    Result := Pointer(NativeInt(aObject) + NativeInt(fFieldOffset))
  else
    Result := nil;
end;

destructor TProperty.Destroy;
begin
  fExtensions.Free;
  inherited;
end;

{ TPropertyData }

constructor TPropertyData.Create(aParentMeta: TMetaBasite; aProperty: TRttiProperty; aIsInherited: boolean; aNaming: TNaming);
begin
  fPropertyType := ptData;
  inherited;

  fMeta := TMetaBank.RegisterType(RttiProperty.PropertyType.Handle);
  fWritable := fRttiProperty.IsWritable;

  var defaultIsDefined: boolean := False;
  for var attribute: TCustomAttribute in aProperty.GetAttributes do
    if attribute.ClassType = TDefaultAttribute then
    begin
      var defaultAttribute: TDefaultAttribute := TDefaultAttribute(attribute);
      if VarType(defaultAttribute.DefaultValue) = varBoolean then
        fDefault := Ord(boolean(defaultAttribute.DefaultValue)) // a Variant's True is -1
      else
        fDefault := defaultAttribute.DefaultValue;

      defaultIsDefined := True;
    end;

  if not defaultIsDefined then
    case fRttiProperty.PropertyType.TypeKind of
      tkInteger, tkInt64, tkFloat, tkEnumeration:
        fDefault := 0;
      tkUString:
        fDefault := '';
    end
  // a default given as text ([TDefault('false')]) converted into the property's type once, invariant
  else if VarIsStr(fDefault) and (fRttiProperty.PropertyType.TypeKind <> tkUString) then
    fDefault := DefaultFromText(string(fDefault));
end;

function TPropertyData.DefaultFromText(const aText: string): variant;
begin
  if Meta.fValuesAliases.Count > 0 then
  begin
    var aliasValue: variant;
    if Meta.fValuesAliases.TryGetKeyByValue(aText, aliasValue) then
      Exit(aliasValue);
  end;

  // text that does not fit the type gives the type's own default, like a property without one
  Result := 0;
  case fRttiProperty.PropertyType.TypeKind of
    tkInteger:
      begin
        var ordinalValue: Int64;
        if TryStrToInt64(aText, ordinalValue) and OrdinalFitsType(ordinalValue, Meta.fOrdType) then
          Result := ordinalValue;
      end;
    tkInt64:
      if Meta.fUnsigned then
      begin
        var unsignedValue: UInt64;
        if TryStrToUInt64(aText, unsignedValue) then
          Result := Int64(unsignedValue); // as its bits, like ReadOrdinal/WriteOrdinal
      end
      else
      begin
        var ordinalValue: Int64;
        if TryStrToInt64(aText, ordinalValue) then
          Result := ordinalValue;
      end;
    tkFloat:
      if Meta.fFloatType = ftCurr then
      begin
        var currencyValue: Currency;
        if TryStrToCurr(aText, currencyValue, FormatSettings.Invariant) then
          Result := currencyValue;
      end
      else if Meta.fFloatType in [ftSingle, ftDouble] then
      begin
        // straight to the field's type: through Extended it is rounded twice
        var doubleValue: Double;
        var singleValue: Single;
        if Meta.fFloatType = ftDouble then
        begin
          if TUtility.TryFloatFromText(aText, doubleValue) then
            Result := doubleValue;
        end
        else if TUtility.TryFloatFromText(aText, singleValue) then
          Result := singleValue;
      end
      else
      begin
        var floatValue: Extended;
        if TUtility.TryFloatFromText(aText, floatValue) then
          Result := floatValue;
      end;
    tkEnumeration:
      Result := Meta.EnumValueDef(aText, 0);
  end;
end;

function TPropertyData.GetMeta: TMetaType;
begin
  Result := TMetaType(inherited Meta);
end;

function TPropertyData.GetterMethod(aObject: TBasite): TMethod;
begin
  Result.Code := MethodAddress(aObject, fGetterAddress);
  Result.Data := aObject;
end;

function TPropertyData.GetValue(aObject: TBasite): string;

  function TryGetAliasForValue(aValuesAliases: TDualDictionary<variant, string>; const aValue: variant; out aAlias: string)
    : boolean; inline;
  begin
    if aValuesAliases.Count = 0 then
      Exit(False);

    Result := aValuesAliases.TryGetValueByKey(aValue, aAlias);
  end;

begin
  Result := '';
  if (aObject = nil) or (fPropertyType <> ptData) then
    Exit;

  var fieldData: Pointer := DataPointer(aObject);
  if fGetterIsField then
  begin
    if fieldData <> nil then
      Result := Meta.DataToText(fieldData);
    Exit;
  end;

  case fRttiProperty.PropertyType.TypeKind of
    tkInteger, tkInt64:
      begin
        var ordinalValue: Int64 := ReadOrdinal(aObject, fieldData);
        if Meta.fUnsigned then
        begin
          if not TryGetAliasForValue(Meta.ValuesAliases, UInt64(ordinalValue), Result) then
            Result := UIntToStr(UInt64(ordinalValue));
        end
        else if not TryGetAliasForValue(Meta.ValuesAliases, ordinalValue, Result) then
          Result := IntToStr(ordinalValue);
      end;
    tkFloat:
      if Meta.fFloatType = ftCurr then
      begin
        var currencyValue: Currency := ReadCurrency(aObject, fieldData);
        if not TryGetAliasForValue(Meta.ValuesAliases, currencyValue, Result) then
          Result := CurrToStr(currencyValue, FormatSettings.Invariant);
      end
      else
      begin
        var floatValue: Extended := ReadFloat(aObject, fieldData);
        if not TryGetAliasForValue(Meta.ValuesAliases, floatValue, Result) then
          Result := TUtility.FloatText(floatValue, Meta.fFloatType, Meta.fPlainNumber);
      end;
    tkUString:
      begin
        if fGetterIsField then
          Result := PUnicodeString(fieldData)^
        else
          Result := TGetterString(GetterMethod(aObject));

        if Meta.ValuesAliases.Count > 0 then
        begin
          var Alias: string;
          if Meta.ValuesAliases.TryGetValueByKey(Result, Alias) then
            Result := Alias;
        end;
      end;
    tkEnumeration:
      begin
        var enumValue: integer := ReadOrdinal(aObject, fieldData);
        if not TryGetAliasForValue(Meta.ValuesAliases, enumValue, Result) then
          Result := Meta.EnumName[enumValue];
      end;
  end;
end;

function TPropertyData.MethodAddress(aObject: TBasite; aMethod: Pointer): Pointer;
begin
  // some info: https://theroadtodelphi.com/2015/09/25/getting-the-getter-and-setter-of-a-property-using-rtti/
  if (IntPtr(aMethod) and PROPSLOT_MASK) = PROPSLOT_VIRTUAL then // virtual
    Result := PPointer(PNativeUInt(aObject)^ + (UIntPtr(aMethod) and $FFFF))^
  else // static
    Result := Pointer(aMethod);
end;

function TPropertyData.ReadCurrency(aObject: TBasite; aFieldData: Pointer): Currency;
begin
  if fGetterIsField then
    Result := PCurrency(aFieldData)^
  else
    Result := TGetterCurrency(GetterMethod(aObject));
end;

function TPropertyData.ReadFloat(aObject: TBasite; aFieldData: Pointer): Extended;
begin
  if fGetterIsField then
    case Meta.fFloatType of
      ftSingle:
        Result := PSingle(aFieldData)^;
      ftDouble:
        Result := PDouble(aFieldData)^;
      ftComp:
        Result := PComp(aFieldData)^;
    else
      Result := PExtended(aFieldData)^;
    end
  else
    case Meta.fFloatType of
      ftSingle:
        Result := TGetterSingle(GetterMethod(aObject));
      ftDouble:
        Result := TGetterDouble(GetterMethod(aObject));
      ftComp:
        Result := TGetterComp(GetterMethod(aObject));
    else
      Result := TGetterExtended(GetterMethod(aObject));
    end;
end;

function TPropertyData.ReadOrdinal(aObject: TBasite; aFieldData: Pointer): Int64;
begin
  if fRttiProperty.PropertyType.TypeKind = tkInt64 then
  begin
    if fGetterIsField then
      Result := PInt64(aFieldData)^
    else
      Result := TGetterInt64(GetterMethod(aObject));
  end
  else if fGetterIsField then
    Result := ReadOrdinalFieldValue(aFieldData, Meta.fOrdType)
  else
    Result := OrdinalOfType(TGetterInteger(GetterMethod(aObject)), Meta.fOrdType);
end;

procedure TPropertyData.CopyValue(aSource, aTarget: TBasite);
begin
  if not fWritable then
    Exit;

  var sourceData: Pointer := DataPointer(aSource);
  var targetData: Pointer := DataPointer(aTarget);
  case fRttiProperty.PropertyType.TypeKind of
    tkInteger, tkInt64, tkEnumeration:
      WriteOrdinal(aTarget, targetData, ReadOrdinal(aSource, sourceData));
    tkFloat:
      if fGetterIsField and fSetterIsField then // its bits: Comp and Extended through a Double (Win64) would lose digits
        Move(sourceData^, targetData^, fRttiProperty.PropertyType.TypeSize)
      else if Meta.fFloatType = ftCurr then
        WriteCurrency(aTarget, targetData, ReadCurrency(aSource, sourceData))
      else
        WriteFloat(aTarget, targetData, ReadFloat(aSource, sourceData));
    tkUString:
      begin
        var value: string;
        if fGetterIsField then
          value := PUnicodeString(sourceData)^
        else
          value := TGetterString(GetterMethod(aSource));
        if fSetterIsField then
          PUnicodeString(targetData)^ := value
        else
          TSetterString(SetterMethod(aTarget))(value);
      end;
  end;
end;

function TPropertyData.ReadString(aObject: TBasite; aFieldData: Pointer): string;
begin
  if fGetterIsField then
    Result := PUnicodeString(aFieldData)^
  else
    Result := TGetterString(GetterMethod(aObject));
end;

function TPropertyData.SameValue(aObject, aOther: TBasite): boolean;
begin
  var data: Pointer := DataPointer(aObject);
  var otherData: Pointer := DataPointer(aOther);
  case fRttiProperty.PropertyType.TypeKind of
    tkInteger, tkInt64, tkEnumeration:
      Result := ReadOrdinal(aObject, data) = ReadOrdinal(aOther, otherData);
    tkFloat:
      if Meta.fFloatType = ftCurr then
        Result := ReadCurrency(aObject, data) = ReadCurrency(aOther, otherData)
      else if (Meta.fFloatType = ftComp) and fGetterIsField then // a Comp through a Win64 Double would lose digits
        Result := PInt64(data)^ = PInt64(otherData)^
      else
      begin
        var value: Extended := ReadFloat(aObject, data);
        var other: Extended := ReadFloat(aOther, otherData);
        Result := (value = other) or (IsNan(value) and IsNan(other));
      end;
    tkUString:
      Result := ReadString(aObject, data) = ReadString(aOther, otherData);
  else
    Result := True;
  end;
end;

function TPropertyData.ValueHash(aObject: TBasite): integer;
begin
  var data: Pointer := DataPointer(aObject);
  case fRttiProperty.PropertyType.TypeKind of
    tkInteger, tkInt64, tkEnumeration:
      begin
        var value: Int64 := ReadOrdinal(aObject, data);
        Result := THashBobJenkins.GetHashValue(value, SizeOf(value));
      end;
    tkFloat:
      begin
        var value: Double;
        if Meta.fFloatType = ftCurr then
          value := ReadCurrency(aObject, data)
        else if (Meta.fFloatType = ftComp) and fGetterIsField then
          value := PInt64(data)^
        else
          value := ReadFloat(aObject, data);
        if IsNan(value) then
          value := NaN // one NaN's bits
        else if value = 0 then
          value := 0; // -0 too
        Result := THashBobJenkins.GetHashValue(value, SizeOf(value));
      end;
    tkUString:
      Result := THashBobJenkins.GetHashValue(ReadString(aObject, data));
  else
    Result := 0;
  end;
end;

procedure TPropertyData.SetDefaultValue(aObject: TBasite);
begin
  if (aObject = nil) or (fPropertyType <> ptData) or not fWritable then
    Exit;

  var fieldData: Pointer := DataPointer(aObject);
  if fSetterIsField and (fieldData = nil) then
    Exit;

  case fRttiProperty.PropertyType.TypeKind of
    tkInteger, tkInt64, tkEnumeration:
      WriteOrdinal(aObject, fieldData, fDefault);
    tkFloat:
      if Meta.fFloatType = ftCurr then
        WriteCurrency(aObject, fieldData, fDefault)
      else
        WriteFloat(aObject, fieldData, fDefault);
    tkUString:
      begin
        if fSetterIsField then
          PUnicodeString(fieldData)^ := string(fDefault)
        else
          TSetterString(SetterMethod(aObject))(string(fDefault));
      end;
  end;
end;

function TPropertyData.SetterMethod(aObject: TBasite): TMethod;
begin
  Result.Code := MethodAddress(aObject, fSetterAddress);
  Result.Data := aObject;
end;

procedure TPropertyData.SetValue(aObject: TBasite; const aValue: string);
begin
  if not TrySetValue(aObject, aValue) then
    aObject.SetPresentBit(fIndex, True);
end;

function TPropertyData.TrySetValue(aObject: TBasite; const aValue: string): boolean;
begin
  Result := True;
  if (aObject = nil) or (fPropertyType <> ptData) or not fWritable then
    Exit;

  if not fSetterIsField then
    Result := TrySetBySetter(aObject, aValue)
  else
  begin
    var fieldData: Pointer := DataPointer(aObject);
    if fieldData = nil then
      Exit;
    Result := Meta.TextToData(aValue, fieldData, fDefault);
  end;
  aObject.SetPresentBit(fIndex, Result);
end;

// parsed as for a field, into a buffer of the property's type, then given to the setter
function TPropertyData.TrySetBySetter(aObject: TBasite; const aValue: string): boolean;
var
  buffer: array[0..15] of byte; // the largest value: Extended, 10 bytes on Win32; not inline: 10.3 takes no structured type
begin
  if fRttiProperty.PropertyType.TypeKind = tkUString then
  begin
    var text: string;
    Result := Meta.TextToData(aValue, @text, fDefault);
    TSetterString(SetterMethod(aObject))(text);
    Exit;
  end;

  Result := Meta.TextToData(aValue, @buffer, fDefault);
  case fRttiProperty.PropertyType.TypeKind of
    tkInteger, tkEnumeration:
      WriteOrdinal(aObject, nil, ReadOrdinalFieldValue(@buffer, Meta.fOrdType));
    tkInt64:
      WriteOrdinal(aObject, nil, PInt64(@buffer)^);
    tkFloat:
      case Meta.fFloatType of
        ftCurr:
          WriteCurrency(aObject, nil, PCurrency(@buffer)^);
        ftSingle:
          WriteFloat(aObject, nil, PSingle(@buffer)^);
        ftDouble:
          WriteFloat(aObject, nil, PDouble(@buffer)^);
        ftComp:
          WriteFloat(aObject, nil, PComp(@buffer)^);
      else
        WriteFloat(aObject, nil, PExtended(@buffer)^);
      end;
  end;
end;

function TPropertyData.ValueIsDefault(aObject: TBasite): boolean;
begin
  Result := True;

  if (aObject = nil) or (fPropertyType <> ptData) then
    Exit;

  var fieldData: Pointer := DataPointer(aObject);
  if fGetterIsField and (fieldData = nil) then
    Exit;

  case fRttiProperty.PropertyType.TypeKind of
    tkInteger, tkInt64, tkEnumeration:
      Result := ReadOrdinal(aObject, fieldData) = fDefault;
    tkFloat:
      // exact, in the property's own type: SameValue takes 1.23E-13 for 0 on Win64 and 1E-20 on Win32, and the value is not written
      case Meta.fFloatType of
        ftCurr:
          Result := ReadCurrency(aObject, fieldData) = Currency(fDefault);
        ftSingle:
          begin
            var singleValue: Single := ReadFloat(aObject, fieldData);
            var singleDefault: Single := fDefault;
            Result := singleValue = singleDefault;
          end;
        ftDouble:
          begin
            var doubleValue: Double := ReadFloat(aObject, fieldData);
            var doubleDefault: Double := fDefault;
            Result := doubleValue = doubleDefault;
          end;
      else
        Result := ReadFloat(aObject, fieldData) = Extended(fDefault);
      end;
    tkUString:
      begin
        var stringValue: string;
        if fGetterIsField then
          stringValue := PUnicodeString(fieldData)^
        else
          stringValue := TGetterString(GetterMethod(aObject));
        Result := stringValue = string(fDefault);
      end;
  end;
end;

procedure TPropertyData.WriteCurrency(aObject: TBasite; aFieldData: Pointer; const aValue: Currency);
begin
  if fSetterIsField then
    PCurrency(aFieldData)^ := aValue
  else
    TSetterCurrency(SetterMethod(aObject))(aValue);
end;

procedure TPropertyData.WriteFloat(aObject: TBasite; aFieldData: Pointer; const aValue: Extended);
begin
  if fSetterIsField then
    case Meta.fFloatType of
      ftSingle:
        PSingle(aFieldData)^ := aValue;
      ftDouble:
        PDouble(aFieldData)^ := aValue;
      ftComp:
        PComp(aFieldData)^ := aValue;
    else
      PExtended(aFieldData)^ := aValue;
    end
  else
    case Meta.fFloatType of
      ftSingle:
        TSetterSingle(SetterMethod(aObject))(aValue);
      ftDouble:
        TSetterDouble(SetterMethod(aObject))(aValue);
      ftComp:
        TSetterComp(SetterMethod(aObject))(aValue);
    else
      TSetterExtended(SetterMethod(aObject))(aValue);
    end;
end;

procedure TPropertyData.WriteOrdinal(aObject: TBasite; aFieldData: Pointer; aValue: Int64);
begin
  if fRttiProperty.PropertyType.TypeKind = tkInt64 then
  begin
    if fSetterIsField then
      PInt64(aFieldData)^ := aValue
    else
      TSetterInt64(SetterMethod(aObject))(aValue);
  end
  else if fSetterIsField then
    WriteOrdinalFieldValue(aFieldData, Meta.fOrdType, aValue)
  else // a smaller ordinal parameter takes the low bits of the register
    TSetterInteger(SetterMethod(aObject))(Integer(aValue));
end;

{ TPropertyClass }

function TPropertyClass.GetMeta: TMetaClass;
begin
  Result := TMetaClass(inherited Meta);
end;

function TPropertyClass.GetTypeClass: TClass;
begin
  Result := fRttiProperty.PropertyType.Handle.TypeData.ClassType;
end;

function TPropertyClass.ObjectPointer(aParentObject: TBasite): PObject;
begin
  Result := DataPointer(aParentObject);
end;

{ TPropertyBasite }

constructor TPropertyBasite.Create(aParentMeta: TMetaBasite; aProperty: TRttiProperty; aIsInherited: boolean; aNaming: TNaming);
begin
  fPropertyType := ptBasite;
  inherited;

  fMeta := TypeClass.Meta;
end;

function TPropertyBasite.GetMeta: TMetaBasite;
begin
  Result := TMetaBasite(inherited Meta);
end;

function TPropertyBasite.GetTypeClass: TBasiteClass;
begin
  Result := TBasiteClass(inherited TypeClass);
end;

function TPropertyBasite.ObjectPointer(aParentObject: TBasite): PBasite;
begin
  Result := DataPointer(aParentObject);
end;

{ TPropertyBasiteList }

constructor TPropertyBasiteList.Create(aParentMeta: TMetaBasite; aProperty: TRttiProperty; aIsInherited: boolean; aNaming: TNaming);
begin
  fPropertyType := ptBasiteList;
  inherited;

  fMeta := TMetaBank.GetMeta(TypeClass);
  if fMeta = nil then
    fMeta := TMetaBank.RegisterList(TypeClass);
end;

function TPropertyBasiteList.GetMeta: TMetaBasiteList;
begin
  Result := TMetaBasiteList(inherited Meta);
end;

function TPropertyBasiteList.ObjectPointer(aParentObject: TBasite): PBasiteList;
begin
  Result := DataPointer(aParentObject);
end;

{ TPropertyDataList }

constructor TPropertyDataList.Create(aParentMeta: TMetaBasite; aProperty: TRttiProperty; aIsInherited: boolean; aNaming: TNaming);
begin
  fPropertyType := ptDataList;
  inherited;

  // the generated list class inherits TBasiteValueList<T>: its Access names T and the functions for it
  var accessMethod: TRttiMethod := aProperty.PropertyType.GetMethod('Access');
  fAccess := accessMethod.Invoke(aProperty.PropertyType.Handle.TypeData.ClassType, []).AsType<TBasiteValueListAccess>;
  fMeta := TMetaBank.RegisterType(fAccess.ItemType);
end;

procedure TPropertyDataList.AddText(aParentObject: TBasite; const aText: string);
begin
  CreateList(aParentObject);
  Meta.TextToData(aText, fAccess.Add(ObjectPointer(aParentObject)^), Null);
  aParentObject.SetPresentBit(fIndex, True);
end;

function TPropertyDataList.TryAddText(aParentObject: TBasite; const aText: string): boolean;
begin
  CreateList(aParentObject);
  var list: TObject := ObjectPointer(aParentObject)^;
  Result := Meta.TextToData(aText, fAccess.Add(list), Null);
  if Result then
    aParentObject.SetPresentBit(fIndex, True)
  else
    fAccess.Delete(list, fAccess.Count(list) - 1);
end;

procedure TPropertyDataList.ClearList(aParentObject: TBasite);
begin
  if ObjectPointer(aParentObject)^ <> nil then
    fAccess.Clear(ObjectPointer(aParentObject)^);
end;

procedure TPropertyDataList.CopyList(aSource, aTarget: TBasite);
begin
  var source: TObject := ObjectPointer(aSource)^;
  if (source = nil) or (fAccess.Count(source) = 0) then
    Exit;
  CreateList(aTarget);
  fAccess.AddAll(ObjectPointer(aTarget)^, source);
end;

function TPropertyDataList.SameItems(aObject, aOther: TBasite): boolean;
begin
  var list: TObject := ObjectPointer(aObject)^;
  var other: TObject := ObjectPointer(aOther)^;
  if (list = nil) or (other = nil) then
    Result := Count(aObject) = Count(aOther)
  else
    Result := fAccess.Equal(list, other);
end;

function TPropertyDataList.ItemsHash(aObject: TBasite): integer;
begin
  if Count(aObject) = 0 then
    Result := 0
  else
    Result := fAccess.Hash(ObjectPointer(aObject)^);
end;

function TPropertyDataList.Count(aParentObject: TBasite): integer;
begin
  var list: TObject := ObjectPointer(aParentObject)^;
  if list = nil then
    Result := 0
  else
    Result := fAccess.Count(list);
end;

procedure TPropertyDataList.CreateList(aParentObject: TBasite);
begin
  if ObjectPointer(aParentObject)^ = nil then
    ObjectPointer(aParentObject)^ := fAccess.New(fRttiProperty.PropertyType.Handle.TypeData.ClassType);
end;

function TPropertyDataList.GetMeta: TMetaType;
begin
  Result := TMetaType(inherited Meta);
end;

function TPropertyDataList.ItemText(aParentObject: TBasite; aIndex: integer): string;
begin
  Result := Meta.DataToText(fAccess.Item(ObjectPointer(aParentObject)^, aIndex));
end;

function TPropertyDataList.ObjectPointer(aParentObject: TBasite): PObject;
begin
  Result := DataPointer(aParentObject);
end;

{ TPropertyList }

function TPropertyList.Add(aProperty: TProperty): integer;
begin
  aProperty.fIndex := Count;
  fHashedList.AddOrSetValue(aProperty.Name, aProperty);
  fCodeNames.TryAdd(aProperty.RttiProperty.Name, aProperty); // the first one wins, an ancestor's
  Result := inherited Add(aProperty)
end;

constructor TPropertyList.Create(aParentMeta: TMetaBasite);

  procedure AddProperties(aClass: TBasiteClass; aNaming: TNaming; aIsParentClass: boolean = False);

    function DeterminePropertyType(aProperty: TRttiProperty): TPropertyType; inline;
    begin
      Result := ptNotSupported;

      if (aProperty.Visibility <> mvPublished) or not aProperty.IsReadable then
        Exit;

      if aProperty.PropertyType.TypeKind in [tkInteger, tkInt64, tkFloat, tkUString, tkEnumeration]
      then
        Exit(ptData);

      if aProperty.PropertyType.TypeKind = tkClass then
      begin
        if aProperty.PropertyType.Handle.TypeData.ClassType.InheritsFrom(TBasite) then
          Exit(ptBasite);

        if GetBasiteListClass(aProperty.PropertyType.Handle.TypeData.ClassType) <> nil then
          Exit(ptBasiteList);

        if IsBasiteValueListClass(aProperty.PropertyType.Handle.TypeData.ClassType) then
          Exit(ptDataList);
      end;
    end;

  begin
    if (aClass.ClassParent <> nil) and (aClass.ClassParent <> TBasite) then
      AddProperties(aClass.ClassParent, aNaming);

    for var rttiProperty: TRttiProperty in TMetaBank.RttiContext.GetType(aClass.ClassInfo).GetDeclaredProperties do
    begin
      var propertyInfo: TProperty;;
      case DeterminePropertyType(rttiProperty) of
        ptBasite:
          propertyInfo := TPropertyBasite.Create(fParentMeta, rttiProperty, not aIsParentClass, aNaming);
        ptBasiteList:
          propertyInfo := TPropertyBasiteList.Create(fParentMeta, rttiProperty, not aIsParentClass, aNaming);
        ptDataList:
          propertyInfo := TPropertyDataList.Create(fParentMeta, rttiProperty, not aIsParentClass, aNaming);
        ptData:
          propertyInfo := TPropertyData.Create(fParentMeta, rttiProperty, not aIsParentClass, aNaming);
      else
        Continue;
      end;
      Add(propertyInfo);
    end;
  end;

begin
  inherited Create;
  fParentMeta := aParentMeta;
  fHashedList := TDictionary<string, TProperty>.Create;
  fCodeNames := TDictionary<string, TProperty>.Create;

  if fParentMeta.ClassItself.InheritsFrom(TBasite) then
    AddProperties(TBasiteClass(fParentMeta.ClassItself), fParentMeta.Naming, True);
end;

destructor TPropertyList.Destroy;
begin
  fCodeNames.Free;
  fHashedList.Free;
  inherited;
end;

function TPropertyList.Get(const aName: string; var aProperty: TProperty): boolean;
begin
  Result := fHashedList.TryGetValue(aName, aProperty);
end;

function TPropertyList.GetByCodeName(const aName: string; var aProperty: TProperty): boolean;
begin
  Result := fCodeNames.TryGetValue(aName, aProperty);
end;

function TPropertyList.GetEnumerator: TEnumerator;
begin
  Result.fList := Self;
  Result.fIndex := -1;
end;

function TPropertyList.TEnumerator.GetCurrent: TProperty;
begin
  Result := fList.List[fIndex];
end;

function TPropertyList.TEnumerator.MoveNext: boolean;
begin
  Inc(fIndex);
  Result := fIndex < fList.Count;
end;

{ TMeta }

constructor TMeta.Create(aRttiType: TRttiType);
begin
  fRttiType := aRttiType;
  fSimplifiedName := TUtility.SimplifiedGenericName(aRttiType.Name);
  fFullName := fRttiType.QualifiedName;

  fUnitQualifiedName := fRttiType.QualifiedName;
  var cursor: PChar := PChar(fUnitQualifiedName) + High(fUnitQualifiedName) - 1;
  while cursor <> PChar(fUnitQualifiedName) do
  begin
    if cursor^ = '.' then
    begin
      cursor^ := #0;
      fUnitQualifiedName := PChar(fUnitQualifiedName);
      cursor^ := '.';
      break;
    end;
    Dec(cursor);
  end;

  fIsSystem := fUnitQualifiedName = 'System';

  fNaming := cBasiteDefaultNaming;
  for var attribute: TCustomAttribute in fRttiType.GetAttributes do
    if attribute.ClassType.InheritsFrom(TNamingAttribute) then
    begin
      fNaming := TNamingAttribute(attribute).Naming;
      break;
    end;

  fExtensions := TObjectList<TMetaExtension>.Create;
end;

destructor TMeta.Destroy;
begin
  fExtensions.Free;
  inherited;
end;

{ TMetaClass }

constructor TMetaClass.Create(aClass: TClass);
begin
  fClassItself := aClass;
  inherited Create(TMetaBank.RttiContext.GetType(fClassItself));
  fCreateMethod := RttiType.GetMethod('Create');

  // found there by a class that names itself
  TMetaBank.Instance.Items.Add(aClass.ClassInfo, Self);
  TMetaBank.Instance.fUnfinished.Add(Self);
end;

destructor TMetaClass.Destroy;
begin
  // its constructor raised: Items would free it again
  if TMetaBank.Instance.fUnfinished.Remove(Self) >= 0 then
    TMetaBank.Instance.Items.ExtractPair(fClassItself.ClassInfo);
  inherited;
end;

// TRAP: other threads read the slot (vmtAutoTable) without the lock: whole metadata only, an atomic write; not writable: only slower
procedure TMetaClass.SaveMetaClass;
begin
  var slot: PPointer := PPointer(NativeInt(fClassItself) + vmtAutoTable);

  {$IFDEF MSWINDOWS}
  var oldProtect: DWORD;
  if not VirtualProtect(slot, SizeOf(Pointer), PAGE_EXECUTE_READWRITE, oldProtect) then
    Exit;

  try
    AtomicExchange(slot^, Pointer(Self));
  finally
    var dummy: DWORD;
    VirtualProtect(slot, SizeOf(Pointer), oldProtect, dummy);
  end;
  {$ENDIF}
  {$IFDEF POSIX}
  // whole pages, left writable: POSIX cannot tell their original protection (code and data never share a page)
  var pageSize: NativeUInt := sysconf(_SC_PAGESIZE);
  var page: Pointer := Pointer(NativeUInt(slot) and not (pageSize - 1));
  if mprotect(page, NativeUInt(slot) - NativeUInt(page) + SizeOf(NativeUInt), PROT_READ or PROT_WRITE) <> 0 then
    Exit;

  AtomicExchange(slot^, Pointer(Self));
  {$ENDIF}
end;

{ TMetaBasite }

constructor TMetaBasite.Create(aClass: TBasiteClass);
begin
  inherited Create(aClass);
  fProperties := TPropertyList.Create(Self);
end;

destructor TMetaBasite.Destroy;
begin
  fProperties.Free;
  inherited;
end;

function TMetaBasite.Counterpart(aProperty: TProperty; out aOwn: TProperty): boolean;
begin
  aOwn := nil;
  if aProperty = nil then
    Exit(True);
  Result := aProperty.Index < fProperties.Count;
  if Result then
    aOwn := fProperties[aProperty.Index];
end;

function TMetaBasite.GetClassItself: TBasiteClass;
begin
  Result := TBasiteClass(inherited ClassItself);
end;

{ TMetaBasiteList }

function TMetaBasiteList.CreateList(aOwner: TBasite): TBasiteList;
begin
  // class of TBasiteList<T> is refused (E2021): the virtual Create runs on a new instance
  Result := TBasiteList(ClassItself.NewInstance);
  try
    Result.Create;
    Result.AfterConstruction;
    Result.Owner := aOwner;
  except
    Result.Free;
    raise;
  end;
end;

{ TMetaType }

constructor TMetaType.Create(aType: PTypeInfo);
begin
  inherited Create(TMetaBank.RttiContext.GetType(aType));

  for var attribute: TCustomAttribute in RttiType.GetAttributes do
    if attribute.ClassType.InheritsFrom(TPlainNumberAttribute) then
      fPlainNumber := True
    else if attribute.ClassType.InheritsFrom(TBaseTypeAttribute) then
    begin
      // of another unit: its full name; of this one: its name, in a class TClass.TName
      var baseTypeName: string := TBaseTypeAttribute(attribute).BaseType;
      var rttiBaseType: TRttiType := TMetaBank.RttiContext.FindType(UnitQualifiedName + '.' + baseTypeName);
      if rttiBaseType = nil then
        rttiBaseType := TMetaBank.RttiContext.FindType(baseTypeName);
      if rttiBaseType <> nil then
      begin
        fBaseType := TMetaBank.RegisterType(rttiBaseType.Handle);
        fPlainNumber := fPlainNumber or fBaseType.fPlainNumber;
      end;
    end;

  if (fBaseType = nil) and (UnitQualifiedName <> 'System') then
    case RttiType.TypeKind of
      tkUString:
        fBaseType := TMetaBank.RegisterType(TypeInfo(string));
      tkInteger:
        fBaseType := TMetaBank.RegisterType(TypeInfo(integer));
      tkInt64:
        fBaseType := TMetaBank.RegisterType(TypeInfo(Int64));
      tkFloat:
        fBaseType := TMetaBank.RegisterType(TypeInfo(Extended));
      tkEnumeration:
        fBaseType := TMetaBank.RegisterType(TypeInfo(integer));
    end;

  case RttiType.TypeKind of
    tkInteger:
      fOrdType := RttiType.AsOrdinal.OrdType;
    tkInt64: // the RTL's own test for an unsigned 64-bit type (System.TypInfo)
      fUnsigned := GetTypeData(aType).MinInt64Value > GetTypeData(aType).MaxInt64Value;
    tkFloat:
      fFloatType := GetTypeData(aType).FloatType;
  end;

  if RttiType.TypeKind = tkEnumeration then
  begin
    fOrdType := RttiType.AsOrdinal.OrdType;
    fIsBoolean := GetTypeData(aType).BaseType^ = TypeInfo(boolean); // also through type copies (TBooleanST = type boolean)

    fEnumNames := THashedStringList.Create;
    fEnumExact := TDictionary<string, integer>.Create;

    var enums: TRttiOrdinalType := RttiType.AsOrdinal;
    var defaultNames: TArray<string>;
    SetLength(defaultNames, enums.MaxValue - enums.MinValue + 1);
    for var i := enums.MinValue to enums.MaxValue do
      defaultNames[i - enums.MinValue] := TUtility.GetEnumerationName(aType, i);

    for var attribute: TCustomAttribute in RttiType.GetAttributes do
      if attribute.ClassType.InheritsFrom(TEnumNamingAttribute) then
      begin
        fEnumOwnNaming := True;
        for var i := enums.MinValue to enums.MaxValue do
          defaultNames[i - enums.MinValue] := TUtility.GetEnumerationName(aType, i, TEnumNamingAttribute(attribute).Naming);
      end;

    FillEnumNames(defaultNames);
  end;

  fValuesAliases := TDualDictionary<variant, string>.Create;
  for var attribute: TCustomAttribute in RttiType.GetAttributes do
    if attribute.ClassType.InheritsFrom(TValueAliasAttribute) then
      fValuesAliases.Add(TValueAliasAttribute(attribute).Value, TValueAliasAttribute(attribute).Alias);
end;

procedure TMetaType.FillEnumNames(const aDefaultNames: TArray<string>);
begin
  fEnumNames.Clear;
  fEnumExact.Clear;
  for var defaultName: string in aDefaultNames do
    fEnumNames.Add(defaultName);

  // custom captions - the exact XML text an item's name does not give (t="s", "<", "True" next to "true")
  for var attribute: TCustomAttribute in RttiType.GetAttributes do
    if attribute.ClassType.InheritsFrom(TEnumCaptionAttribute) then
    begin
      var attrubuteEnumCaption: TEnumCaptionAttribute := TEnumCaptionAttribute(attribute);
      if attrubuteEnumCaption.Caption.IsEmpty then
        Continue;

      var elementIndex: integer := -1;
      for var i := 0 to High(aDefaultNames) do
        if aDefaultNames[i] = attrubuteEnumCaption.Caption then
        begin
          elementIndex := i;
          break;
        end;
      if elementIndex < 0 then
        for var i := 0 to High(aDefaultNames) do
          if SameText(aDefaultNames[i], attrubuteEnumCaption.Caption) then
          begin
            elementIndex := i;
            break;
          end;
      if elementIndex >= 0 then
        fEnumNames[elementIndex] := attrubuteEnumCaption.CustomCaption;
    end;

  for var i := 0 to fEnumNames.Count - 1 do
    fEnumExact.TryAdd(fEnumNames[i], i); // the first one wins
end;

procedure TMetaType.SetItemNaming(aNaming: TNaming);
begin
  if (fEnumNames = nil) or fEnumOwnNaming or fIsBoolean then // xs:boolean is true and false whatever the schema's lists are
    Exit;

  var enums: TRttiOrdinalType := RttiType.AsOrdinal;
  var defaultNames: TArray<string>;
  SetLength(defaultNames, enums.MaxValue - enums.MinValue + 1);
  for var i := enums.MinValue to enums.MaxValue do
    defaultNames[i - enums.MinValue] := TUtility.GetEnumerationName(RttiType.Handle, i, aNaming);
  FillEnumNames(defaultNames);
end;

destructor TMetaType.Destroy;
begin
  fValuesAliases.Free;
  fEnumExact.Free;
  fEnumNames.Free;
  inherited;
end;

function TMetaType.DataToText(aData: Pointer): string;

  function Alias(const aValue: variant; out aAlias: string): boolean;
  begin
    Result := (fValuesAliases.Count > 0) and fValuesAliases.TryGetValueByKey(aValue, aAlias);
  end;

begin
  Result := '';
  case RttiType.TypeKind of
    tkInteger, tkInt64:
      begin
        var ordinalValue: Int64;
        if RttiType.TypeKind = tkInt64 then
          ordinalValue := PInt64(aData)^
        else
          ordinalValue := ReadOrdinalFieldValue(aData, fOrdType);
        if fUnsigned then
        begin
          if not Alias(UInt64(ordinalValue), Result) then
            Result := UIntToStr(UInt64(ordinalValue));
        end
        else if not Alias(ordinalValue, Result) then
          Result := IntToStr(ordinalValue);
      end;
    tkFloat:
      if fFloatType = ftCurr then
      begin
        if not Alias(PCurrency(aData)^, Result) then
          Result := CurrToStr(PCurrency(aData)^, FormatSettings.Invariant);
      end
      else
      begin
        var floatValue: Extended;
        case fFloatType of
          ftSingle:
            floatValue := PSingle(aData)^;
          ftDouble:
            floatValue := PDouble(aData)^;
          ftComp:
            floatValue := PComp(aData)^;
        else
          floatValue := PExtended(aData)^;
        end;
        if not Alias(floatValue, Result) then
          Result := TUtility.FloatText(floatValue, fFloatType, fPlainNumber);
      end;
    tkUString:
      if not Alias(PUnicodeString(aData)^, Result) then
        Result := PUnicodeString(aData)^;
    tkEnumeration:
      begin
        var enumValue: integer := ReadOrdinalFieldValue(aData, fOrdType);
        if not Alias(enumValue, Result) then
          Result := EnumName[enumValue];
      end;
  end;
end;

function TMetaType.TextToData(const aText: string; aData: Pointer; const aDefault: variant): boolean;
begin
  if (fValuesAliases.Count > 0) or ((RttiType.TypeKind <> tkUString) and HasOuterWhitespace(aText)) then
    Result := ParseText(PreparedText(aText), aData)
  else
    Result := ParseText(aText, aData);
  if not Result then
    WriteDefault(aData, aDefault);
end;

function TMetaType.PreparedText(const aText: string): string;
begin
  Result := aText;
  if RttiType.TypeKind <> tkUString then
    Result := Trim(Result); // xs:whiteSpace collapse: <n> 12 </n> is 12

  if fValuesAliases.Count > 0 then
  begin
    var aliasValue: variant;
    if fValuesAliases.TryGetKeyByValue(Result, aliasValue) then
      Result := VarToStr(aliasValue);
  end;
end;

// parsed into the type itself: a value out of its range fails here instead of overflowing on assignment
function TMetaType.ParseText(const aValue: string; aData: Pointer): boolean;
begin
  Result := True;
  case RttiType.TypeKind of
    tkInteger:
      begin
        var ordinalValue: Int64;
        Result := TryStrToInt64(aValue, ordinalValue) and OrdinalFitsType(ordinalValue, fOrdType);
        if Result then
          WriteOrdinalFieldValue(aData, fOrdType, ordinalValue);
      end;
    tkInt64:
      if fUnsigned then
      begin
        var unsignedValue: UInt64;
        Result := TryStrToUInt64(aValue, unsignedValue);
        if Result then
          PInt64(aData)^ := Int64(unsignedValue);
      end
      else
        Result := TryStrToInt64(aValue, PInt64(aData)^);
    tkFloat:
      case fFloatType of
        ftSingle:
          Result := TUtility.TryFloatFromText(aValue, PSingle(aData)^);
        ftDouble:
          Result := TUtility.TryFloatFromText(aValue, PDouble(aData)^);
        ftCurr:
          Result := TryCurrencyFromText(aValue, PCurrency(aData)^);
      else
        begin
          var floatValue: Extended;
          Result := TUtility.TryFloatFromText(aValue, floatValue) and ((fFloatType <> ftComp) or TUtility.FloatFitsComp(floatValue));
          if Result and (fFloatType = ftComp) then
            PComp(aData)^ := floatValue
          else if Result then
            PExtended(aData)^ := floatValue;
        end;
      end;
    tkUString:
      PUnicodeString(aData)^ := aValue;
    tkEnumeration:
      begin
        var enumValue: integer := EnumValueDef(aValue, -1);
        Result := enumValue >= 0;
        if Result then
          WriteOrdinalFieldValue(aData, fOrdType, enumValue);
      end;
  end;
end;

// a list item has no default of its own: Null - zero
procedure TMetaType.WriteDefault(aData: Pointer; const aDefault: variant);
begin
  var defaultValue: variant := aDefault;
  if VarIsNull(defaultValue) then
    defaultValue := 0;

  case RttiType.TypeKind of
    tkInteger, tkEnumeration:
      WriteOrdinalFieldValue(aData, fOrdType, Int64(defaultValue));
    tkInt64:
      PInt64(aData)^ := Int64(defaultValue); // UInt64's default holds the bits
    tkFloat:
      case fFloatType of
        ftSingle:
          PSingle(aData)^ := defaultValue;
        ftDouble:
          PDouble(aData)^ := defaultValue;
        ftCurr:
          PCurrency(aData)^ := defaultValue;
        ftComp:
          PComp(aData)^ := Extended(defaultValue);
      else
        PExtended(aData)^ := defaultValue;
      end;
  end;
end;

function TMetaType.EnumValueDef(const aEnumName: string; aDefault: integer): integer;
begin
  // the exact text first (true and True are two values), then ignoring case - lenient for data written by hand
  var enumIndex: integer;
  if (fEnumExact = nil) or not fEnumExact.TryGetValue(aEnumName, enumIndex) then
    enumIndex := fEnumNames.IndexOf(aEnumName);
  if (enumIndex < 0) and fIsBoolean then // xs:boolean: true, false, 1, 0 (Excel and SOAP headers write 1)
    if aEnumName = '1' then
      enumIndex := Ord(True)
    else if aEnumName = '0' then
      enumIndex := Ord(False);
  Result := IfThen(enumIndex < 0, aDefault, enumIndex);
end;

function TMetaType.GetEnumName(aEnumValue: integer): string;
begin
  if (fEnumNames = nil) or (aEnumValue > fEnumNames.Count - 1) then
    Result := ''
  else
    Result := fEnumNames[aEnumValue];
end;

function TMetaType.IsSystemType: boolean;
begin
  Result := fBaseType = nil;
end;

{ TMetaBank }

constructor TMetaBank.Create;
begin
  if Instance <> nil then
    Exit;

  fRttiContext := TRttiContext.Create;
  Instance := inherited Create;

  Locker := TCriticalSection.Create;
  Items := TObjectDictionary<Pointer, TMeta>.Create([doOwnsValues]);
  Extensions := TObjectList<TMetaBankExtension>.Create;
  fUnfinished := TList<TMetaClass>.Create;
end;

procedure TMetaBank.BeginBuild;
begin
  Inc(fBuilds);
end;

procedure TMetaBank.EndBuild;
begin
  Dec(fBuilds);
  if fBuilds > 0 then
    Exit;
  for var meta: TMetaClass in fUnfinished do
    meta.SaveMetaClass;
  fUnfinished.Clear;
end;

// all that was built together goes: each may name the one that raised
procedure TMetaBank.BuildRaised;
begin
  Dec(fBuilds);
  if fBuilds > 0 then
    Exit;
  var unfinished: TArray<TMetaClass> := fUnfinished.ToArray;
  fUnfinished.Clear;
  for var meta: TMetaClass in unfinished do
    Items.Remove(meta.ClassItself.ClassInfo);
end;

class procedure TMetaBank.CreateExtensions(aMeta: TMeta);
begin
  if Instance.Extensions.Count = 0 then
    Exit;

  aMeta.Extensions.Clear;
  for var extension: TMetaBankExtension in Instance.Extensions do
    aMeta.Extensions.Add(extension.ItemCreate(aMeta));

  if aMeta.ClassType = TMetaBasite then
    for var propertyInfo: TProperty in TMetaBasite(aMeta).Properties do
      CreateExtensions(propertyInfo);
end;

class constructor TMetaBank.Create;
begin
  TMetaBank.Create;
end;

class procedure TMetaBank.CreateExtensions(aProperty: TProperty);
begin
  if Instance.Extensions.Count = 0 then
    Exit;

  aProperty.Extensions.Clear;
  for var extension: TMetaBankExtension in Instance.Extensions do
    aProperty.Extensions.Add(extension.PropertyCreate(aProperty));
end;

class destructor TMetaBank.Destroy;
begin
  Instance.Free;
end;

destructor TMetaBank.Destroy;
begin
  Locker.Free;
  Extensions.Free;
  Items.Free;
  fUnfinished.Free;
  inherited;
end;

class function TMetaBank.GetMeta(aClass: TClass): TMeta;
begin
  Result := TMeta(Pointer(NativeInt(aClass) + vmtAutoTable)^);
end;

class function TMetaBank.RegisterClass(aClass: TBasiteClass): TMetaBasite;
var meta: TMeta absolute Result;
var metaClass: TMetaClass absolute Result;
begin
  Instance.Locker.Enter;
  try
    if not Instance.Items.TryGetValue(aClass.ClassInfo, meta) or (meta.ClassType <> TMetaBasite) then
    begin
      Instance.BeginBuild;
      try
        metaClass := TMetaBasite.Create(aClass);
        CreateExtensions(metaClass);
      except
        Instance.BuildRaised;
        raise;
      end;
      Instance.EndBuild;
    end;
  finally
    Instance.Locker.Leave;
  end;
end;

class function TMetaBank.RegisterExtension(aClass: TMetaBankExtensionClass): TMetaBankExtension;
begin
  Instance.Locker.Enter;
  try
    for var extension in Instance.Extensions do
      if extension.ClassType = aClass then
        Exit(extension); // extension is already registered

    Result := aClass.Create;
    Result.fIndex := Instance.Extensions.Add(Result);
    for var item: TMeta in Instance.Items.Values do
    begin
      item.Extensions.Add(Result.ItemCreate(item));

      if item.ClassType = TMetaBasite then
        for var propertyInfo: TProperty in TMetaBasite(item).Properties do
          propertyInfo.Extensions.Add(Result.PropertyCreate(propertyInfo));
    end;
  finally
    Instance.Locker.Leave;
  end;
end;

class function TMetaBank.RegisterList(aListClass: TClass): TMetaBasiteList;
var meta: TMeta absolute Result;
var metaClass: TMetaClass absolute Result;
begin
  Instance.Locker.Enter;
  try
    if not Instance.Items.TryGetValue(aListClass.ClassInfo, meta) or (meta.ClassType <> TMetaBasiteList) then
    begin
      var listClass: TClass := GetBasiteListClass(aListClass);
      if listClass = nil then // turns out not a TBasiteList class in the end
        Exit;

      var itemClassName: string := PChar(listClass.ClassName) + CBasiteListNameLength + 1;
      SetLength(itemClassName, High(itemClassName) - 1);
      var rttiItemType: TRttiType := RttiContext.FindType(itemClassName);
      if rttiItemType = nil then // means something is wrong with the item class name
        Exit;
      if not rttiItemType.Handle.TypeData.ClassType.InheritsFrom(TBasite) then // that BasiteList contains non-TBasite items
        Exit;

      Instance.BeginBuild;
      try
        Result := TMetaBasiteList.Create(aListClass);
        // self-nested lists: the TMetaBasiteList is in Items first, only then the item meta is read/initialized
        Result.fItemMeta := TBasiteClass(rttiItemType.Handle.TypeData.ClassType).Meta;
        CreateExtensions(metaClass);
      except
        Instance.BuildRaised;
        raise;
      end;
      Instance.EndBuild;
    end;
  finally
    Instance.Locker.Leave;
  end;
end;

class function TMetaBank.RegisterType(aType: PTypeInfo): TMetaType;
var
  meta: TMeta absolute Result;
  metaType: TMetaType absolute Result;
begin
  if not(aType.Kind in [tkInteger, tkInt64, tkFloat, tkEnumeration, tkUString]) then
    Exit(nil);

  Instance.Locker.Enter;
  try
    if not Instance.Items.TryGetValue(aType, meta) or (meta.ClassType <> TMetaType) then
    begin
      metaType := TMetaType.Create(aType);
      Instance.Items.AddOrSetValue(aType, metaType);
      CreateExtensions(metaType);
    end;
  finally
    Instance.Locker.Leave;
  end;
end;

{ TMetaExtension }

constructor TMetaExtension.Create(aMeta: TMeta);
begin
  fMeta := aMeta;
end;

{ TMetaBankExtension }

constructor TMetaBankExtension.Create;
begin
  inherited;
end;

class procedure TMetaBankExtension.RegisterExtension;
begin
  TMetaBank.RegisterExtension(Self);
end;

{ TBaseTypeAttribute }

constructor TBaseTypeAttribute.Create(const aBaseType: string);
begin
  fBaseType := aBaseType;
end;

{ TPropertyExtension }

constructor TPropertyExtension.Create(aProperty: TProperty);
begin
  fProperty := aProperty;
end;

end.
