# Makes each distinct QR code once for the whole suite. A code is a pure function of its text and options, and making one
# takes 5 to 15 ms; the style guide page carries two and the host page one, and the sweep of the secrecy spec requests
# those pages thousands of times. The key is the text and the options, so a page that carried any other text would get its
# own code, and a refusal by the gem is never stored: every try is refused again.
module QrCodeCache
  CODES = Concurrent::Map.new
  ENABLED = Concurrent::AtomicBoolean.new(true)

  # Runs the block with the gem making every code itself (the specs of the cache compare the two).
  def self.without
    ENABLED.make_false
    yield
  ensure
    ENABLED.make_true
  end

  # The gem's own signature is a string and any further arguments, so the key is both, and the string is a frozen copy: a
  # caller that changed its string afterwards could not move the entry.
  def new(data, *args, **options)
    return super unless ENABLED.true?

    key = [ (data.is_a?(String) ? data.dup.freeze : data), args, options ]
    CODES.compute_if_absent(key) { super }
  end
end

RQRCode::QRCode.singleton_class.prepend(QrCodeCache)
