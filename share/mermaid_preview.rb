# Preview-only Asciidoctor extension used by adoc-live.
# Turns [mermaid] listing/literal/open blocks (any extra positional attrs,
# e.g. [mermaid,flow,svg], are ignored) into <pre class="mermaid"> so the
# browser-side mermaid.js can draw them. The PDF export does not load this.
# Theme: :mermaid-theme: (default neutral), same attribute and default as the PDF.
require 'asciidoctor/extensions'
require 'cgi'

class AdocLiveMermaidBlock < Asciidoctor::Extensions::BlockProcessor
  use_dsl
  named :mermaid
  on_context :listing, :literal, :open, :paragraph
  parse_content_as :raw

  def process parent, reader, attrs
    src = reader.lines.join("\n")
    title = attrs['title'] ? %(<div class="title">#{parent.apply_title_subs attrs['title']}</div>) : ''
    id = attrs['id'] ? %( id="#{attrs['id']}") : ''
    html = %(<div#{id} class="imageblock adoc-live-mermaid"><div class="content">) +
           %(<pre class="mermaid" data-theme="#{CGI.escapeHTML(parent.document.attr 'mermaid-theme', 'neutral')}">#{CGI.escapeHTML src}</pre></div>#{title}</div>)
    create_pass_block parent, html, {}, subs: nil
  end
end

Asciidoctor::Extensions.register { block AdocLiveMermaidBlock }
