/// The image formats the baker reads and writes.
///
/// The output keeps the source's format, so PNG stays lossless and dynamic
/// HEIC stays HEIC.
enum WallpaperFormat: Equatable {
    case heic
    case jpeg
    case png

    /// The format for an ImageIO type identifier, or nil if unsupported.
    init?(typeIdentifier: String) {
        switch typeIdentifier {
        case "public.heic": self = .heic
        case "public.jpeg": self = .jpeg
        case "public.png": self = .png
        default: return nil
        }
    }

    /// The ImageIO type identifier to write.
    var typeIdentifier: String {
        switch self {
        case .heic: "public.heic"
        case .jpeg: "public.jpeg"
        case .png: "public.png"
        }
    }

    /// The file name extension of cached output.
    var fileExtension: String {
        switch self {
        case .heic: "heic"
        case .jpeg: "jpg"
        case .png: "png"
        }
    }

    /// Whether the format compresses lossily, so the quality applies.
    var isLossy: Bool { self != .png }

    /// Whether a file of this format may hold several frames.
    ///
    /// An animated PNG is not a wallpaper, so only HEIC does.
    var allowsMultipleFrames: Bool { self == .heic }

    /// The black ends on a multiple of this many pixels, counted along the
    /// stored pixel grid; 1 means on any row.
    ///
    /// Lossy coders work in blocks from the top left. When the black ends
    /// inside a block, the content below bleeds into the black rows above
    /// (ADR 0001). Measured at quality 0.9:
    ///
    /// - HEIC: 32 px, HEVC's largest transform block. A 16 px line is not
    ///   enough from about 2048 px wide: the encoder then uses 32 px blocks
    ///   over smooth content, and black ending on a 16 px line inside one
    ///   leaked 1 to 2/255 up to 16 rows above it.
    /// - JPEG: 16 px, the block of subsampled chroma. Black ending on a
    ///   16 px line stays exactly #000000; ending 8 px past one leaks up to
    ///   41/255 into the 8 rows above.
    /// - PNG is lossless, so the black ends where the covered rows end.
    var codingBlockSize: Int {
        switch self {
        case .heic: 32
        case .jpeg: 16
        case .png: 1
        }
    }

    /// Black rows needed past the rows that must be exactly #000000,
    /// before aligning to ``codingBlockSize``.
    ///
    /// HEIC: with the black ending on a block line, chroma upsampling still
    /// blends the last black row with the row below (up to 53/255, bright
    /// and dark content, 640 x 400 to 6016 x 3384 px), and HEVC deblocking
    /// may change up to three rows beside a block edge, so three rows are
    /// kept. JPEG on a 16 px line and PNG need none.
    var bleedRows: Int {
        switch self {
        case .heic: 3
        case .jpeg, .png: 0
        }
    }
}
