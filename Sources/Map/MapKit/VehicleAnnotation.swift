import MapKit

/// MKAnnotation wrapper for a vehicle. Holds its pre-rendered marker image so
/// the delegate's viewFor stays trivial.
final class VehicleAnnotation: NSObject, MKAnnotation {
    let vehicle: Vehicle
    var markerImage: UIImage?

    init(_ vehicle: Vehicle) { self.vehicle = vehicle }

    var coordinate: CLLocationCoordinate2D { vehicle.coordinate }
}

/// Renders the full marker image but reports a SMALLER circular collision frame
/// than the image. MapKit clusters annotations whose collision circles overlap,
/// so shrinking the circle makes clusters break apart at a lower zoom and lets
/// neighbouring markers overlap a little instead of merging into a count bubble.
final class VehicleMarkerAnnotationView: MKAnnotationView {
    static let reuseID = "vehicle"

    /// Fraction of the marker image used for the view's frame. Collision hiding is
    /// off (collisionMode = .none) so pins never disappear — overlapping ones just
    /// layer; this only keeps the tappable frame tidy (full image draws outside it).
    static let collisionScale: CGFloat = 0.8

    private let imageView = UIImageView()

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        clipsToBounds = false          // let the full image draw outside the small bounds
        collisionMode = .none          // never hide overlapping pins — let them layer
        imageView.contentMode = .center
        imageView.isUserInteractionEnabled = false
        addSubview(imageView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// The full-size marker to display, independent of the (smaller) collision bounds.
    var markerImage: UIImage? {
        didSet {
            imageView.image = markerImage
            guard let size = markerImage?.size else { return }
            imageView.bounds = CGRect(origin: .zero, size: size)
            let d = max(size.width, size.height) * Self.collisionScale
            bounds = CGRect(x: 0, y: 0, width: d, height: d)   // smaller frame → less clustering
            setNeedsLayout()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        imageView.center = CGPoint(x: bounds.midX, y: bounds.midY)
    }

    /// Keep the whole visible marker tappable even though the collision bounds is
    /// smaller than the image.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        bounds.contains(point) || imageView.frame.contains(point)
    }
}
