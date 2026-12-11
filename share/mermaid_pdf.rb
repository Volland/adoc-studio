# PDF-side Asciidoctor extension used by `adoc pdf`.
# Renders [mermaid] blocks (listing/literal/open; extra positional attrs such
# as [mermaid,flow,svg] are ignored) to PNG with mmdc, then inserts them as
# image blocks. PNG, not SVG: Mermaid draws labels as HTML <foreignObject>,
# which asciidoctor-pdf's SVG renderer can't display.
#
# Renders are cached by content (~/Library/Caches or ~/.cache/adoc-mermaid), so only
# new or changed diagrams cost a Chrome launch (~1 s each).
# Document attributes:  :mermaid-theme: neutral (default)|default|dark|forest
#                       :mermaid-scale: 3   (pixel density of the PNG)
require 'asciidoctor/extensions'
require 'digest'
require 'fileutils'
require 'open3'
require 'tmpdir'

class AdocMermaidPdfBlock < Asciidoctor::Extensions::BlockProcessor
  include Asciidoctor::Logging
  use_dsl
  named :mermaid
  on_context :listing, :literal, :open, :paragraph
  parse_content_as :raw

  SHARE = ENV['ADOC_SHARE'] || File.expand_path('~/.local/share/adoc-live')
  CACHE = File.join(ENV['XDG_CACHE_HOME'] ||
    File.expand_path(RUBY_PLATFORM.include?('darwin') ? '~/Library/Caches' : '~/.cache'), 'adoc-mermaid')

  def mmdc
    @mmdc ||= ENV['ADOC_MMDC'] ||
      ENV['PATH'].split(File::PATH_SEPARATOR).map { |d| File.join d, 'mmdc' }.find { |f| File.executable? f } ||
      File.expand_path('~/.local/bin/mmdc')
  end

  def process parent, reader, attrs
    doc = parent.document
    src = reader.lines.join("\n")
    theme = doc.attr 'mermaid-theme', 'neutral'
    scale = (doc.attr 'mermaid-scale', '3').to_i.clamp(1, 6)
    FileUtils.mkdir_p CACHE
    out = File.join CACHE, %(#{Digest::SHA1.hexdigest [src, theme, scale].join("\0")}.png)

    unless File.file? out
      err = render src, out, theme, scale
      if err
        msg = summary err
        cur = parent.document.reader.cursor_at_prev_line rescue nil
        logger.warn %(mermaid: diagram failed to render#{cur ? %( near #{cur}) : ''}: #{msg})
        attrs['title'] = %(Mermaid diagram failed to render: #{msg})
        return create_listing_block parent, src, attrs
      end
    end

    w, _h = png_size out
    img_attrs = { 'target' => out, 'alt' => attrs['alt'] || 'diagram' }
    img_attrs['title'] = attrs['title'] if attrs['title']
    img_attrs['id'] = attrs['id'] if attrs['id']
    # Print at the diagram's natural size (CSS px -> pt); asciidoctor-pdf
    # shrinks anything wider than the text column. An explicit pdfwidth wins.
    img_attrs['pdfwidth'] = attrs['pdfwidth'] || %(#{(w.to_f / scale * 0.75).round}pt) if w
    %w(align float role width).each { |k| img_attrs[k] = attrs[k] if attrs[k] }
    create_image_block parent, img_attrs
  end

  def render src, out, theme, scale
    Dir.mktmpdir 'adoc-mermaid' do |dir|
      input = File.join dir, 'in.mmd'
      tmp = File.join dir, 'out.png'
      File.write input, src
      cmd = [mmdc, '-q', '-i', input, '-o', tmp, '-t', theme, '-s', scale.to_s, '-b', 'white']
      cfg = File.join SHARE, 'puppeteer.json'
      cmd += ['-p', cfg] if File.file? cfg
      begin
        _o, e, st = Open3.capture3(*cmd)
      rescue SystemCallError => ex
        return %(cannot run mmdc (#{ex.message}); install with: npm install -g @mermaid-js/mermaid-cli)
      end
      return (e.strip.empty? ? %(mmdc exited with #{st.exitstatus}) : e) unless st.success? && File.file?(tmp)
      FileUtils.mv tmp, out
      nil
    end
  end

  def summary err
    lines = err.lines.map(&:strip).reject(&:empty?)
    (lines.find { |l| l =~ /error/i } || lines.first || 'unknown error').sub(/\AError:\s*/, '')
  end

  def png_size path
    File.open(path, 'rb') { |f| f.read(24) }.unpack('@16NN')
  rescue StandardError
    nil
  end
end

Asciidoctor::Extensions.register { block AdocMermaidPdfBlock }
