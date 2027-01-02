# abstraction-provenance: {"artifact_sha256": "6e36ba78379f50f4a5aec234b9399563e390f3eb76a8e14aa96fe9987482cf55", "source_sha256": "cfda9f84a045ac058a2da970596e7427b3aff440e7c1d0ea709e021ef15ed725", "target_language": "ruby"}
# relocalize.go — portiert nach ruby
# Quelle: go, Manager: relocalize.go
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

def postprocess_localized_docs(docs_root:, target_lang:, localized_files:)
  return unless target_lang.present? && target_lang != "en" && localized_files.any?

  routes = load_route_index(docs_root:, target_lang:)

  localized_files.each do |path|
    content = File.read(path)
    front_matter, body = split_front_matter(content)

    rewritten_body = routes.localize_body_links(body)
    next if rewritten_body == body

    output = rewritten_body
    output = "---\n#{front_matter}\n---\n\n#{rewritten_body}" if front_matter.present?

    File.write(path, output, mode: 0o644)
  end
end
