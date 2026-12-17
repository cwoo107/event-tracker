# Validates a has_many_attached of images without a gem:
#
#   validates :photos, attached_images: { content_types: %w[image/jpeg], max_size: 15.megabytes, max_count: 30 }
#
# Reads the blobs' content_type/byte_size, which Active Storage fills in
# before validation for both multipart uploads (identified server-side
# from the file's bytes) and direct uploads (declared when the blob was
# created). One error per problem file, named, so a batch upload says
# which photo was rejected.
class AttachedImagesValidator < ActiveModel::EachValidator
  def validate_each(record, attribute, attachments)
    return unless attachments.attached?

    max_count = options[:max_count]
    if max_count && attachments.size > max_count
      record.errors.add(attribute, "limit reached - keep it to #{max_count} or fewer")
    end

    attachments.each do |attachment|
      blob = attachment.blob
      if options[:content_types] && options[:content_types].exclude?(blob.content_type)
        record.errors.add(attribute, "#{blob.filename} isn't a supported image (use JPEG, PNG, WebP, HEIC or GIF)")
      elsif options[:max_size] && blob.byte_size > options[:max_size]
        record.errors.add(attribute, "#{blob.filename} is larger than #{max_size_label}")
      end
    end
  end

  private

  def max_size_label
    ActiveSupport::NumberHelper.number_to_human_size(options[:max_size])
  end
end
